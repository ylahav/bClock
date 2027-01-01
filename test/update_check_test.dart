// Put this in test/ and point the import at your copy of update_check.dart.
// In a Flutter app, import package:flutter_test/flutter_test.dart instead.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:bclock/update_check.dart';

void main() {
  test('versions sort in release order', () {
    const order = [
      '0.1.0-beta.3', '0.1.0-beta.4', '0.1.0-beta.10', '0.1.0-rc.1', '0.1.0',
      '1.0.0', '1.0.1-rc.1', '1.0.1', '1.2.2', '1.2.10', '1.10.0', //
    ];
    for (var i = 0; i < order.length; i++) {
      for (var j = 0; j < order.length; j++) {
        expect(compareVersions(order[i], order[j]).sign, (i - j).sign,
            reason: '${order[i]} and ${order[j]}');
      }
    }
    expect(compareVersions('1.2.2+7', '1.2.2'), 0);
    expect(() => compareVersions('0.1.0.3', '0.1.0'), throwsFormatException);
  });

  group('the version file', () {
    late HttpServer server;
    late Uri address;
    late Future<void> Function(HttpResponse) answer;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      address = Uri.parse('http://127.0.0.1:${server.port}/');
      server.listen((r) async {
        try {
          await answer(r.response);
          await r.response.close();
        } catch (_) {}
      });
    });
    tearDown(() => server.close(force: true));

    Future<AppUpdate?> ask(String installed, {String os = 'windows'}) =>
        fetchUpdate(
          app: 'bFiles',
          installed: installed,
          os: os,
          source: address,
          timeout: const Duration(milliseconds: 500),
        );
    void file(String version,
        {String channel = 'stable', String app = 'bFiles'}) {
      answer = (r) async => r.write(jsonEncode({
            'app': app, 'version': version, 'channel': channel,
            'notes': ['Faster search'],
            'files': {'windows': {}, 'linux-deb': {}}, //
          }));
    }

    test('offers a newer version, with its notes', () async {
      file('0.1.0-beta.10', channel: 'beta');
      final u = await ask('0.1.0-beta.3');
      expect(u!.version, '0.1.0-beta.10');
      expect(u.notes, ['Faster search']);
    });
    test('offers the final release to a beta', () async {
      file('0.1.0');
      expect((await ask('0.1.0-beta.3'))!.version, '0.1.0');
    });
    test('offers nothing for the same or an older version', () async {
      file('1.0.0');
      expect(await ask('1.0.0'), isNull);
      expect(await ask('1.0.1'), isNull);
    });
    test('does not offer a beta or test build to a final release', () async {
      file('1.1.0-beta.1', channel: 'beta');
      expect(await ask('1.0.0'), isNull);
      file('1.1.0', channel: 'test');
      expect(await ask('1.0.0'), isNull);
    });
    test('needs a package for this system', () async {
      file('1.1.0');
      expect(await ask('1.0.0', os: 'linux'), isNotNull);
      expect(await ask('1.0.0', os: 'macos'), isNull);
    });
    test('refuses wrong, broken, redirected, huge and slow answers', () async {
      Future<void> refused() =>
          expectLater(ask('1.0.0'), throwsA(isA<UpdateCheckException>()));
      file('1.1.0', app: 'bClock');
      await refused();
      file('newest');
      await refused();
      answer = (r) async => r.write('<html>');
      await refused();
      answer = (r) async => r.write('{"app":"bFiles","files":[]}');
      await refused();
      answer = (r) async {
        r.statusCode = 302;
        r.headers.set('location', '/');
      };
      await refused();
      answer = (r) async => r.write('x' * 70000);
      await refused();
      answer = (r) => Future.delayed(const Duration(seconds: 1));
      await refused();
      await server.close(force: true);
      await refused();
    });
  });

  test('the watcher checks daily, retries when offline, and can skip',
      () async {
    final settings = <String, String>{};
    var now = DateTime.utc(2027), calls = 0, online = false;
    final shown = <String>[];
    final w = UpdateWatcher(
      app: 'bFiles',
      installed: '0.1.0',
      read: (k) => settings[k],
      write: (k, v) => settings[k] = v,
      onUpdate: (u) => shown.add(u.version),
      now: () => now,
      fetch: () async {
        calls++;
        if (!online) throw const UpdateCheckException('offline');
        return const AppUpdate(version: '0.2.0', notes: []);
      },
    );
    await w.checkIfDue();
    expect((calls, shown.length), (1, 0));
    online = true;
    now = now.add(const Duration(hours: 1));
    await w.checkIfDue();
    expect((calls, shown.length), (2, 1));
    now = now.add(const Duration(hours: 23));
    await w.checkIfDue();
    expect(calls, 2, reason: 'not due yet');
    now = now.add(const Duration(hours: 1));
    await w.checkIfDue();
    expect((calls, shown.length), (3, 2));
    now = now.subtract(const Duration(days: 9));
    await w.checkIfDue();
    expect((calls, shown.length), (4, 3), reason: 'clock moved back');
    await w.skip(const AppUpdate(version: '0.2.0', notes: []));
    now = now.add(const Duration(days: 2));
    await w.checkIfDue();
    expect((calls, shown.length), (5, 3), reason: 'skipped');
    expect((await w.checkNow())!.version, '0.2.0');
    await w.setEnabled(false);
    now = now.add(const Duration(days: 2));
    await w.checkIfDue();
    expect(calls, 6, reason: 'switched off');
  });
}
