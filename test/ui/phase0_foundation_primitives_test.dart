import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/domain/models/alert_text_sanitizer.dart';
import 'package:pooldeck/domain/models/disk_natural_sort.dart';
import 'package:pooldeck/ui/core/formatters.dart';
import 'package:pooldeck/ui/core/widgets/session_scoped_loader.dart';
import 'package:pooldeck/ui/shared_view_models/session_scoped_view_model.dart';
import 'package:provider/provider.dart';

class _TestSessionVm extends SessionScopedViewModel {
  bool readyToLoad = true;

  void setReadyToLoad(bool value) {
    readyToLoad = value;
    safeNotifyListeners();
  }
}

void main() {
  group('AlertTextSanitizer & AlertDto.fromJson', () {
    test('toPlainMultiline converts HTML structure and decodes named & numeric entities', () {
      const raw =
          '<p>Pool &quot;tank&quot; state is <b>DEGRADED</b>:</p><br/>'
          '<ul><li>Drive sda&#39;s cable &amp; bay &#x23;1</li>'
          '<li>Check&#160;port &#65; &lt;slot&gt;</li></ul><br><br><br>End &amp;lt;tag&amp;gt;.';
      final clean = AlertTextSanitizer.toPlainMultiline(raw);
      expect(clean, isNot(contains('<p>')));
      expect(clean, isNot(contains('<br')));
      expect(clean, isNot(contains('<ul>')));
      expect(clean, isNot(contains('<li>')));
      expect(clean, isNot(contains('<b>')));
      expect(clean, contains('Pool "tank" state is DEGRADED:'));
      expect(clean, contains("• Drive sda's cable & bay #1"));
      expect(clean, contains('• Check port A <slot>'));
      expect(clean, contains('End &lt;tag&gt;.'));
      expect(clean, isNot(contains('\n\n\n')));
    });

    test('toPlainInline collapses HTML & newlines to single-line plain text', () {
      const raw =
          '<a href="https://example.com">Link</a><br>Pool <b>"tank"</b><p>is&nbsp;DEGRADED &amp; needs&#32;care</p>';
      final clean = AlertTextSanitizer.toPlainInline(raw);
      expect(clean, 'Link Pool "tank" is DEGRADED & needs care');
    });

    test('AlertDto.fromJson sanitizes formatted HTML and PoolDeckFormatters.stripHtml delegates cleanly', () {
      final dto = AlertDto.fromJson({
        'uuid': 'a-1',
        'level': 'CRITICAL',
        'klass': 'PoolStatus',
        'formatted':
            'Pool tank is DEGRADED:<br><ul><li>Disk sdb REMOVED</li><li>Check &amp; replace</li></ul>',
        'dismissed': false,
      });
      expect(dto.formatted, isNot(contains('<br>')));
      expect(dto.formatted, isNot(contains('<li>')));
      expect(dto.formatted, contains('• Disk sdb REMOVED'));
      expect(dto.formatted, contains('• Check & replace'));
      expect(
        PoolDeckFormatters.stripHtml('<b>Hello</b><br><li>World</li>'),
        AlertTextSanitizer.toPlainMultiline('<b>Hello</b><br><li>World</li>'),
      );
    });
  });

  group('compareDiskDeviceNames', () {
    test('orders Linux sd*, NVMe, and FreeBSD da* names naturally', () {
      final scsi = ['sdaa', 'sdj', 'sdb', 'sda', 'sdab', 'sdz', 'sda10', 'sda2'];
      scsi.sort(compareDiskDeviceNames);
      expect(scsi, ['sda', 'sda2', 'sda10', 'sdb', 'sdj', 'sdz', 'sdaa', 'sdab']);

      final nvme = ['nvme10n1', 'nvme1n1', 'nvme0n1', 'nvme0n10', 'nvme0n2'];
      nvme.sort(compareDiskDeviceNames);
      expect(nvme, ['nvme0n1', 'nvme0n2', 'nvme0n10', 'nvme1n1', 'nvme10n1']);

      final da = ['da10', 'da2', 'da0', 'da1'];
      da.sort(compareDiskDeviceNames);
      expect(da, ['da0', 'da1', 'da2', 'da10']);
    });
  });

  group('TrueNasApiDialect displayName', () {
    test('uses concise release labels without JSON-RPC Dialect suffix', () {
      expect(TrueNasApiDialectFactory.v2510.displayName, 'TrueNAS 25.10');
      expect(TrueNasApiDialectFactory.v270.displayName, 'TrueNAS 27.0+');
    });
  });

  group('SessionScopedLoader', () {
    testWidgets('loads once per session generation and respects TickerMode, isEnabled, and shouldLoad', (tester) async {
      final vm = _TestSessionVm();
      addTearDown(vm.dispose);

      var loadCount = 0;
      var tickerEnabled = false;
      var loaderEnabled = false;
      late StateSetter hostSetState;

      await tester.pumpWidget(
        ChangeNotifierProvider<_TestSessionVm>.value(
          value: vm,
          child: MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) {
                hostSetState = setState;
                return TickerMode(
                  enabled: tickerEnabled,
                  child: SessionScopedLoader<_TestSessionVm>(
                    isEnabled: loaderEnabled,
                    shouldLoad: (v) => v.readyToLoad,
                    onLoad: (_, _) => loadCount++,
                    child: const Text('body'),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      expect(loadCount, 0);

      // Become visible while still disabled -> must not load.
      hostSetState(() => tickerEnabled = true);
      await tester.pump();
      expect(loadCount, 0);

      // Enable while shouldLoad is false -> must not consume generation.
      vm.setReadyToLoad(false);
      hostSetState(() => loaderEnabled = true);
      await tester.pump();
      expect(loadCount, 0);

      // Flip shouldLoad true -> triggers exactly once.
      vm.setReadyToLoad(true);
      await tester.pump();
      expect(loadCount, 1);

      // Unrelated rebuild on same generation -> stays 1.
      hostSetState(() {});
      await tester.pump();
      expect(loadCount, 1);

      // Session switch (`vm.clear()`) increments generation -> triggers again once.
      vm.clear();
      await tester.pump();
      expect(loadCount, 2);

      // Hide tab, switch session, then show tab -> does NOT load while hidden, loads when visible.
      hostSetState(() => tickerEnabled = false);
      await tester.pump();
      vm.clear();
      await tester.pump();
      expect(loadCount, 2);

      hostSetState(() => tickerEnabled = true);
      await tester.pump();
      expect(loadCount, 3);
    });
  });
}
