import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plinth_blocks/plinth_blocks.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bclock/app_version.dart';
import 'package:bclock/l10n/app_localizations.dart';
import 'package:bclock/providers/app_provider.dart';
import 'package:bclock/screens/clock_screen.dart';
import 'package:bclock/screens/settings_screen.dart';
import 'package:bclock/services/update_service.dart';
import 'package:bclock/update_check.dart';

const _newer = AppUpdate(version: '99.0.0', notes: []);

void main() {
  final service = UpdateService.instance;
  final opened = <Uri>[];
  service.openPage = (page) async => opened.add(page);
  var calls = 0;
  void answer(AppUpdate? Function() reply) => service.fetch = () async {
        calls++;
        return reply();
      };

  setUp(() {
    calls = 0;
    opened.clear();
    service.closeNotice();
    service.available = true;
    // AppProvider.load sets the title bar through the runner's channel.
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('bclock/window'), (_) async => null);
  });

  Future<void> open(WidgetTester tester, Widget screen,
      {Map<String, Object> prefs = const {},
      Locale locale = const Locale('en'),
      Size size = const Size(340, 2600)}) async {
    SharedPreferences.setMockInitialValues(prefs);
    final provider = AppProvider();
    await provider.load();
    await service.load();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: screen,
      ),
    ));
    await tester.pump();
  }

  test('appVersion matches pubspec.yaml', () {
    final version = RegExp(r'^version:\s*(\S+)', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync())!
        .group(1);
    expect(appVersion, version);
    expect(compareVersions(appVersion, appVersion), 0); // is a valid version
  });

  testWidgets('a newer version shows on the Clock tab ten seconds after start',
      (tester) async {
    answer(() => _newer);
    await open(tester, const ClockScreen(active: false),
        size: const Size(340, 400));
    service.start();
    addTearDown(service.stop);
    await tester.pump(const Duration(seconds: 9));
    expect(calls, 0);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(calls, 1);
    expect(find.text('bClock 99.0.0 is available'), findsOneWidget);

    await tester.tap(find.text('Download'));
    expect(opened, [Uri.parse('https://bonimba.co.il/download/bclock')]);

    await tester.tap(find.byType(PlinthCloseButton));
    await tester.pump();
    expect(find.byType(PlinthAlert), findsNothing);
    service.stop();
  });

  testWidgets('no request at start with the switch off, or in the Store build',
      (tester) async {
    answer(() => _newer);
    await open(tester, const SettingsScreen());
    await tester.tap(find.text('Check for new versions automatically'));
    await tester.pumpAndSettle();
    expect(service.enabled, isFalse);
    service.start();
    await tester.pump(const Duration(hours: 2));
    service.stop();
    expect(calls, 0);

    await service.setEnabled(true);
    service.available = false;
    service.start();
    await tester.pump(const Duration(hours: 2));
    expect(calls, 0);
  });

  testWidgets('offline at start shows nothing', (tester) async {
    answer(() => throw const UpdateCheckException('offline'));
    await open(tester, const ClockScreen(active: false),
        size: const Size(340, 400));
    service.start();
    await tester.pump(const Duration(seconds: 11));
    service.stop();
    expect(calls, 1);
    expect(find.byType(PlinthAlert), findsNothing);
  });

  testWidgets('Check now gives each answer, with the switch off too',
      (tester) async {
    // A short window: each answer must scroll into view to be tapped.
    await open(tester, const SettingsScreen(),
        prefs: {'flutter.updates.enabled': 'false'},
        size: const Size(340, 323));
    await tester.scrollUntilVisible(find.text('Check now'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Check now'));
    await tester.pumpAndSettle();
    Future<void> check() async {
      await tester.tap(find.text('Check now'));
      await tester.pumpAndSettle();
    }

    answer(() => null);
    await check();
    expect(find.text('You have the latest version'), findsOneWidget);

    answer(() => throw const UpdateCheckException('offline'));
    await check();
    expect(find.text('You have the latest version'), findsNothing);
    expect(find.text("Couldn't check. Are you connected to the internet?"),
        findsOneWidget);

    answer(() => _newer);
    await check();
    expect(find.text('bClock 99.0.0 is available'), findsOneWidget);
    expect(find.textContaining("Couldn't check"), findsNothing);

    await tester.tap(find.text('Skip this version'));
    await tester.pumpAndSettle();
    expect(find.byType(PlinthAlert), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('updates.skipped'), '99.0.0');
  });

  testWidgets('the Store build has no update settings', (tester) async {
    service.available = false;
    await open(tester, const SettingsScreen());
    expect(find.text('Check now'), findsNothing);
    expect(find.text('UPDATES'), findsNothing);
  });

  testWidgets('the notice fits narrow windows in every language',
      (tester) async {
    answer(() => _newer);
    for (final locale in AppLocalizations.supportedLocales) {
      for (final width in [240.0, 340.0]) {
        await open(tester, const SettingsScreen(),
            locale: locale, size: Size(width, 4000));
        await service.checkNow();
        await tester.pumpAndSettle();
        expect(find.byType(PlinthAlert), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$locale at $width');

        await open(tester, const ClockScreen(active: false),
            locale: locale, size: Size(width, 420));
        await tester.pumpAndSettle();
        expect(find.byType(PlinthAlert), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$locale at $width');
        service.closeNotice();
      }
    }
  });
}
