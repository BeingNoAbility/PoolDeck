part of 'embedded_demo_truenas_server.dart';

extension EmbeddedDemoHttpBridge on EmbeddedDemoTrueNasServer {
  /// Serves a `core.download` archive/file directly in memory for
  /// `InMemoryDemoRpcTransport` (zero HTTP sockets).
  List<int> handleInMemoryDownload(String relativePath) {
    final pathOnly = Uri.tryParse(relativePath)?.path ?? relativePath;
    final normalized = pathOnly.startsWith('/_download/')
        ? pathOnly.substring('/_download/'.length)
        : pathOnly;
    final jobId = int.tryParse(normalized.split('/').first);
    final customPayload =
        jobId != null ? _downloadPayloadsByJobId[jobId] : null;
    return customPayload ??
        utf8.encode(
          'POOLDECK-DEMO-TRUENAS-CONFIG-ARCHIVE|version=$versionString|host=$hostname',
        );
  }

  /// Handles `filesystem.put` / `config.upload` directly in memory for
  /// `InMemoryDemoRpcTransport` (zero HTTP sockets).
  Map<String, dynamic> handleInMemoryUpload({
    required String rpcMethod,
    required List<dynamic> rpcParams,
    required String filename,
    required List<int> bytes,
  }) {
    if (simulateReadOnlyUser) {
      throw StateError('[EACCES] Read-only account cannot upload');
    }
    final fileBytes = Uint8List.fromList(bytes);
    if (rpcMethod == 'config.upload') {
      _configUploadCount++;
      final jobId = _nextJobId++;
      _jobs[jobId] = {
        'id': jobId,
        'method': 'config.upload',
        'state': 'SUCCESS',
        'progress': {
          'percent': 100,
          'description':
              'Uploaded TrueNAS config archive (${fileBytes.length} bytes, count=$_configUploadCount).',
        },
        'result': null,
        'error': null,
      };
      return {'job_id': jobId};
    }
    if (rpcMethod != 'filesystem.put' || rpcParams.isEmpty) {
      throw ArgumentError('Unsupported upload method: $rpcMethod');
    }
    final targetPath = rpcParams.first.toString().trim();
    if (!DatasetWritePolicy.isSafeMntPath(targetPath)) {
      throw ArgumentError('Path must stay inside /mnt/');
    }
    _demoFiles[targetPath] = fileBytes;
    final jobId = _nextJobId++;
    _jobs[jobId] = {
      'id': jobId,
      'method': 'filesystem.put',
      'state': 'SUCCESS',
      'progress': {'percent': 100, 'description': 'Uploaded $targetPath'},
      'result': true,
      'error': null,
    };
    return {'job_id': jobId};
  }

  Future<void> _handleHttpUpload(HttpRequest request) async {
    final auth = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    final bearer = auth.startsWith('Bearer ') ? auth.substring(7).trim() : '';
    final queryToken = request.uri.queryParameters['auth_token']?.trim() ?? '';
    final tokenAuthed =
        queryToken.isNotEmpty && _ephemeralAuthTokens.remove(queryToken);
    if (!tokenAuthed && !_apiKeys.contains(bearer)) {
      request.response
        ..statusCode = HttpStatus.unauthorized
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'message': 'Invalid API key or auth token'}));
      await request.response.close();
      return;
    }
    if (simulateReadOnlyUser) {
      request.response
        ..statusCode = HttpStatus.forbidden
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'message': '[EACCES] Read-only account cannot upload'}));
      await request.response.close();
      return;
    }

    final contentType = request.headers.contentType;
    final boundary = contentType?.parameters['boundary'];
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request) {
      builder.add(chunk);
    }
    final rawBytes = builder.takeBytes();
    if (boundary == null || boundary.isEmpty) {
      request.response
        ..statusCode = HttpStatus.badRequest
        ..write('Missing multipart boundary');
      await request.response.close();
      return;
    }

    String? dataJsonStr;
    Uint8List? fileBytes;
    final delim = utf8.encode('--$boundary');
    final parts = EmbeddedDemoTrueNasServer._splitMultipart(rawBytes, delim);
    for (final part in parts) {
      final headerEnd = EmbeddedDemoTrueNasServer._indexOfSequence(part, const [13, 10, 13, 10]);
      if (headerEnd < 0) continue;
      final headerText = utf8.decode(part.sublist(0, headerEnd), allowMalformed: true);
      var body = part.sublist(headerEnd + 4);
      if (body.length >= 2 &&
          body[body.length - 2] == 13 &&
          body[body.length - 1] == 10) {
        body = body.sublist(0, body.length - 2);
      }
      if (headerText.contains('name="data"')) {
        dataJsonStr = utf8.decode(body, allowMalformed: true).trim();
      } else if (headerText.contains('name="file"')) {
        fileBytes = Uint8List.fromList(body);
      }
    }

    if (dataJsonStr == null || fileBytes == null) {
      request.response
        ..statusCode = HttpStatus.badRequest
        ..write('Expected multipart fields "data" and "file"');
      await request.response.close();
      return;
    }

    final decoded = jsonDecode(dataJsonStr) as Map<String, dynamic>;
    final rpcMethod = decoded['method']?.toString() ?? '';
    final rpcParams = (decoded['params'] is List) ? decoded['params'] as List : const [];
    if (rpcMethod == 'config.upload') {
      _configUploadCount++;
      final jobId = _nextJobId++;
      _jobs[jobId] = {
        'id': jobId,
        'method': 'config.upload',
        'state': 'SUCCESS',
        'progress': {
          'percent': 100,
          'description':
              'Uploaded TrueNAS config archive (${fileBytes.length} bytes, count=$_configUploadCount).',
        },
        'result': null,
        'error': null,
      };
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'job_id': jobId}));
      await request.response.close();
      return;
    }
    if (rpcMethod != 'filesystem.put' || rpcParams.isEmpty) {
      request.response
        ..statusCode = HttpStatus.badRequest
        ..write('Unsupported upload method: $rpcMethod');
      await request.response.close();
      return;
    }
    final targetPath = rpcParams.first.toString().trim();
    if (!DatasetWritePolicy.isSafeMntPath(targetPath)) {
      request.response
        ..statusCode = HttpStatus.badRequest
        ..write('Path must stay inside /mnt/');
      await request.response.close();
      return;
    }

    _demoFiles[targetPath] = fileBytes;
    final jobId = _nextJobId++;
    _jobs[jobId] = {
      'id': jobId,
      'method': 'filesystem.put',
      'state': 'SUCCESS',
      'progress': {'percent': 100, 'description': 'Uploaded $targetPath'},
      'result': true,
      'error': null,
    };
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'job_id': jobId}));
    await request.response.close();
  }
}
