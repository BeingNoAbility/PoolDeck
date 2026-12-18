import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/rpc_transport.dart';
import 'package:pooldeck/data/services/transport/tofu_cert_verifier.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

typedef PinResolver = Future<({String? pin, bool forceStrictNoRoots})> Function(
  Uri uri,
);

/// TOFU-pinned HTTP transfer client for TrueNAS `/_download/` and `/_upload`
/// endpoints (with transparent in-memory demo transport bypass).
class TrueNasHttpTransferClient {
  const TrueNasHttpTransferClient({
    required this.rpcClient,
    required this.vaultService,
    required this.resolvePinnedFingerprint,
  });

  final TrueNasRpcClient rpcClient;
  final SecureVaultService vaultService;
  final PinResolver resolvePinnedFingerprint;

  Uri resolveValidatedDownloadUri(
    ResolvedEndpoint endpoint,
    String downloadPath,
  ) {
    final trimmed = downloadPath.trim();
    if (!trimmed.startsWith('/_download/') ||
        trimmed.startsWith('//') ||
        trimmed.contains('://') ||
        trimmed.split('/').contains('..')) {
      throw TrueNasConnectionException(
        'Refusing unsafe core.download path "$trimmed" (must be a relative /_download/ path on the connected NAS).',
      );
    }
    final downloadUri = endpoint.nativeWebUiUri.resolve(trimmed);
    final base = endpoint.nativeWebUiUri;
    if (downloadUri.scheme != base.scheme ||
        downloadUri.host.toLowerCase() != base.host.toLowerCase() ||
        downloadUri.port != base.port) {
      throw TrueNasConnectionException(
        'Refusing cross-origin or scheme-downgraded download URI "$downloadUri" (expected ${base.scheme}://${base.host}:${base.port}).',
      );
    }
    return downloadUri;
  }

  Future<Uint8List> downloadValidatedBytes({
    required NasServerProfile profile,
    required ResolvedEndpoint endpoint,
    required String downloadPath,
    required int maxBytes,
    required String exceededMessage,
    required String httpErrorPrefix,
    required String actionLabel,
    required bool requireNonEmpty,
  }) async {
    final inMemoryDownload =
        rpcClient.activeTransport?.tryDownloadPath(downloadPath);
    if (inMemoryDownload != null) {
      final raw = await inMemoryDownload;
      if (raw.length > maxBytes) {
        throw TrueNasConnectionException(exceededMessage);
      }
      if (requireNonEmpty && raw.isEmpty) {
        throw const TrueNasConnectionException(
          'Downloaded TrueNAS config backup was empty.',
        );
      }
      return Uint8List.fromList(raw);
    }

    final downloadUri = resolveValidatedDownloadUri(endpoint, downloadPath);
    final pinState = profile.useTls
        ? await resolvePinnedFingerprint(endpoint.wsUri)
        : (pin: null, forceStrictNoRoots: false);
    TofuCertificateInfo? rejectedCert;
    final httpClient = _buildPinnedHttpClient(
      useTls: profile.useTls,
      uri: downloadUri,
      pinState: pinState,
      timeout: const Duration(seconds: 20),
      onRejected: (info) => rejectedCert = info,
    );

    try {
      final req = await httpClient
          .getUrl(downloadUri)
          .timeout(const Duration(seconds: 30));
      req.followRedirects = false;
      final resp = await req.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode != HttpStatus.ok) {
        throw TrueNasConnectionException(
          '$httpErrorPrefix HTTP ${resp.statusCode} for $downloadUri',
        );
      }
      final builder = BytesBuilder(copy: false);
      var total = 0;
      await for (final chunk in resp.timeout(const Duration(seconds: 45))) {
        total += chunk.length;
        if (total > maxBytes) {
          throw TrueNasConnectionException(exceededMessage);
        }
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (requireNonEmpty && bytes.isEmpty) {
        throw const TrueNasConnectionException(
          'Downloaded TrueNAS config backup was empty.',
        );
      }
      return bytes;
    } on HandshakeException catch (e) {
      _throwTofuHandshakeError(
        e,
        rejectedCert: rejectedCert,
        pinnedFp: pinState.pin,
        wsUri: endpoint.wsUri,
        actionLabel: actionLabel,
      );
    } finally {
      httpClient.close(force: true);
    }
  }

  Future<void> uploadMultipart({
    required NasServerProfile profile,
    required ResolvedEndpoint endpoint,
    required String? activeSessionApiKey,
    required String rpcMethod,
    required List<dynamic> rpcParams,
    required String filename,
    Uint8List? bytes,
    Stream<List<int>>? fileStream,
    int? fileByteLength,
  }) async {
    assert(bytes != null || (fileStream != null && fileByteLength != null));
    rpcClient.assertMethodAllowed(rpcMethod, rpcParams);

    final transport = rpcClient.activeTransport;
    if (transport != null && transport.supportsInMemoryHttp) {
      if (await _tryInMemoryUpload(
        transport: transport,
        rpcMethod: rpcMethod,
        rpcParams: rpcParams,
        filename: filename,
        bytes: bytes,
        fileStream: fileStream,
      )) {
        return;
      }
    }

    final auth = await _resolveUploadAuth(
      profile: profile,
      activeSessionApiKey: activeSessionApiKey,
    );
    final baseUploadUri = endpoint.nativeWebUiUri.resolve('/_upload');
    final uploadUri = auth.ephemeralToken != null
        ? baseUploadUri.replace(
            queryParameters: <String, String>{
              ...baseUploadUri.queryParameters,
              'auth_token': auth.ephemeralToken!,
            },
          )
        : baseUploadUri;
    final pinState = profile.useTls
        ? await resolvePinnedFingerprint(endpoint.wsUri)
        : (pin: null, forceStrictNoRoots: false);
    TofuCertificateInfo? rejectedCert;
    final httpClient = _buildPinnedHttpClient(
      useTls: profile.useTls,
      uri: uploadUri,
      pinState: pinState,
      timeout: const Duration(seconds: 30),
      onRejected: (info) => rejectedCert = info,
    );

    final boundary =
        '----PoolDeckUpload${DateTime.now().microsecondsSinceEpoch}';
    final metaJson = jsonEncode({'method': rpcMethod, 'params': rpcParams});
    final safeHeaderFile =
        filename.replaceAll(RegExp(r'[\r\n"\\]'), '_').trim();
    final prefixBytes = utf8.encode(
      '--$boundary\r\nContent-Disposition: form-data; name="data"\r\n\r\n$metaJson\r\n'
      '--$boundary\r\nContent-Disposition: form-data; name="file"; '
      'filename="${safeHeaderFile.isEmpty ? 'upload.bin' : safeHeaderFile}"\r\n'
      'Content-Type: application/octet-stream\r\n\r\n',
    );
    final suffixBytes = utf8.encode('\r\n--$boundary--\r\n');
    final totalLength = prefixBytes.length +
        (bytes?.length ?? fileByteLength!) +
        suffixBytes.length;

    try {
      final req = await httpClient
          .postUrl(uploadUri)
          .timeout(const Duration(seconds: 30));
      req.followRedirects = false;
      req.contentLength = totalLength;
      if (auth.bearerKey != null && auth.bearerKey!.isNotEmpty) {
        req.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${auth.bearerKey}',
        );
      }
      req.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      req.add(prefixBytes);
      if (fileStream != null) {
        await req
            .addStream(fileStream.timeout(const Duration(seconds: 45)))
            .timeout(const Duration(minutes: 3));
      } else {
        req.add(bytes!);
      }
      req.add(suffixBytes);
      final resp = await req.close().timeout(const Duration(seconds: 60));
      final respText = await utf8.decoder
          .bind(resp.timeout(const Duration(seconds: 45)))
          .join()
          .timeout(const Duration(seconds: 60));
      if (resp.statusCode != HttpStatus.ok) {
        throw TrueNasConnectionException(
          'Upload HTTP ${resp.statusCode}: $respText',
        );
      }
      final parsed = jsonDecode(respText);
      final jobId = parsed is Map ? (parsed['job_id'] as num?)?.toInt() : null;
      if (jobId != null) {
        await TrueNasJobRunner(rpcClient).awaitJobById(
          jobId,
          methodLabel: rpcMethod,
          timeout: const Duration(seconds: 120),
          allowDisconnectAsReboot: rpcMethod == 'config.upload',
        );
      }
    } on HandshakeException catch (e) {
      _throwTofuHandshakeError(
        e,
        rejectedCert: rejectedCert,
        pinnedFp: pinState.pin,
        wsUri: endpoint.wsUri,
        actionLabel: 'uploading $filename',
      );
    } finally {
      httpClient.close(force: true);
    }
  }

  Future<bool> _tryInMemoryUpload({
    required RpcTransport transport,
    required String rpcMethod,
    required List<dynamic> rpcParams,
    required String filename,
    Uint8List? bytes,
    Stream<List<int>>? fileStream,
  }) async {
    final List<int> memBytes = bytes ??
        await fileStream!
            .fold<BytesBuilder>(
              BytesBuilder(copy: false),
              (b, chunk) => b..add(chunk),
            )
            .then((b) => b.takeBytes());
    final memUpload = transport.tryUploadMultipart(
      rpcMethod: rpcMethod,
      rpcParams: rpcParams,
      filename: filename,
      bytes: memBytes,
    );
    if (memUpload == null) return false;
    final result = await memUpload;
    final rawJobId = result['job_id'];
    if (rawJobId is num) {
      await TrueNasJobRunner(rpcClient).awaitJobById(
        rawJobId.toInt(),
        methodLabel: rpcMethod,
        timeout: const Duration(seconds: 90),
        allowDisconnectAsReboot: rpcMethod == 'config.upload',
      );
    }
    return true;
  }

  HttpClient _buildPinnedHttpClient({
    required bool useTls,
    required Uri uri,
    required ({String? pin, bool forceStrictNoRoots}) pinState,
    required Duration timeout,
    required void Function(TofuCertificateInfo) onRejected,
  }) {
    if (!useTls) return HttpClient()..connectionTimeout = timeout;
    return rpcClient.certVerifier.createHttpClient(
      pinnedFingerprint: pinState.pin,
      connectionTimeout: timeout,
      expectedHost: uri.host,
      expectedPort: uri.port,
      forceStrictNoSystemRoots: pinState.forceStrictNoRoots,
      onRejected: onRejected,
    );
  }

  Future<({String? bearerKey, String? ephemeralToken})> _resolveUploadAuth({
    required NasServerProfile profile,
    required String? activeSessionApiKey,
  }) async {
    String? bearerKey =
        activeSessionApiKey ?? await vaultService.getApiKey(profile.id);
    if ((bearerKey == null || bearerKey.isEmpty) && profile.isDemo) {
      bearerKey = '1-demo-pooldeck-key';
    }
    String? ephemeralToken;
    if (bearerKey == null || bearerKey.isEmpty) {
      try {
        final tokenResult = await rpcClient.call('auth.generate_token', [
          60,
          const <String, dynamic>{},
          false,
          true,
        ]);
        if (tokenResult is String && tokenResult.trim().isNotEmpty) {
          ephemeralToken = tokenResult.trim();
        }
      } catch (e) {
        developer.log(
          'auth.generate_token probe failed; handled below.',
          name: 'pooldeck.http_transfer',
          error: e,
        );
      }
    }
    if (ephemeralToken == null && (bearerKey == null || bearerKey.isEmpty)) {
      throw const TrueNasAuthException(
        'Uploading requires an authenticated Full Admin session token or API key.',
      );
    }
    return (bearerKey: bearerKey, ephemeralToken: ephemeralToken);
  }

  Never _throwTofuHandshakeError(
    HandshakeException e, {
    required TofuCertificateInfo? rejectedCert,
    required String? pinnedFp,
    required Uri wsUri,
    required String actionLabel,
  }) {
    if (rejectedCert != null) {
      if (pinnedFp == null || pinnedFp.isEmpty) {
        throw UntrustedCertificateException(rejectedCert, wsUri: wsUri);
      }
      throw CertificateMismatchException(
        certificate: rejectedCert,
        expectedFingerprint: pinnedFp,
        wsUri: wsUri,
      );
    }
    throw TrueNasConnectionException(
      'TLS handshake failed $actionLabel: ${e.message}',
      cause: e,
    );
  }
}
