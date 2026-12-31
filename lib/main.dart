import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:plinth_components/plinth_components.dart';
import 'package:provider/provider.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:window_manager/window_manager.dart';
import 'l10n/app_localizations.dart';
import 'l10n/plinth_strings_delegate.dart';
import 'providers/app_provider.dart';
import 'services/alarm_service.dart';
import 'services/app_window.dart';
import 'services/legacy_data.dart';
import 'services/mini_window.dart';
import 'services/notification_service.dart';
import 'services/timer_service.dart';
import 'services/tray_service.dart';
import 'services/update_service.dart';
import 'theme/app_theme.dart';
import 'screens/clock_screen.dart';
import 'screens/stopwatch_screen.dart';
import 'screens/timer_screen.dart';
import 'screens/world_clock_screen.dart';
import 'screens/alarm_screen.dart';
import 'widgets/mini_clock.dart';

final _navigatorKey = GlobalKey<NavigatorState>();

/// Parses `--fire <id>` (or `--fire=<id>`) out of the process args. Returns
/// null if the flag isn't present.
String? _parseFireArg(List<String> args) {
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '--fire' && i + 1 < args.length) return args[i + 1];
    if (a.startsWith('--fire=')) return a.substring('--fire='.length);
  }
  return null;
}

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  await windowManager.ensureInitialized();

  // Before the first SharedPreferences read (AppProvider.load).
  await migrateLegacyData();

  final appProvider = AppProvider();
  await appProvider.load();

  AlarmService.instance.navigatorKey = _navigatorKey;
  await AlarmService.instance.load();
  TimerService.instance.navigatorKey = _navigatorKey;
  await TimerService.instance.load();
  await UpdateService.instance.load();
  // Toasts for a ringing alarm or timer; without them the popup still rings.
  await NotificationService.instance.init();

  // `--fire <alarmId>` is passed by the Windows Task Scheduler entry when
  // an alarm fires while the app is closed. Start firing after the first
  // frame so the popup has a Navigator. (`--timer-done` needs nothing
  // here: TimerService.start rings a timer that ended moments ago.)
  final fireId = _parseFireArg(args);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    TrayService.instance.init(
      closeToTray: appProvider.closeToTray,
      strings: AlarmService.instance.strings(),
    );
    AlarmService.instance.start();
    TimerService.instance.start();
    UpdateService.instance.start();
    if (fireId != null) AlarmService.instance.fireById(fireId);
  });
  // Only one bClock runs per exe: the Windows runner folds a later launch
  // (e.g. a task firing while we're open) into this one and forwards its
  // args here.
  const MethodChannel('bclock/window').setMethodCallHandler((call) async {
    if (call.method != 'secondLaunch') return;
    final launchArgs = (call.arguments as List).cast<String>();
    if (launchArgs.contains('--timer-done')) {
      TimerService.instance.fireIfDue();
    }
    final id = _parseFireArg(launchArgs);
    if (id != null) await AlarmService.instance.fireById(id);
  });

  const windowOptions = WindowOptions(
    size: Size(340, 300),
    minimumSize: Size(240, 240),
    title: 'bClock',
    titleBarStyle: TitleBarStyle.normal,
    center: true,
  );

  // A ring's popup needs the full window.
  AppWindow.leaveMini = () => appProvider.setMiniMode(false);

  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    // Closed in mini mode: come back the same way.
    if (appProvider.miniMode) {
      await MiniWindow.enter(appProvider.miniWindowSize, saveNormal: false);
    }
    await windowManager.show();
    await windowManager.focus();
  });

  runApp(
    ChangeNotifierProvider.value(
      value: appProvider,
      child: const BClockApp(),
    ),
  );
}

class BClockApp extends StatelessWidget {
  const BClockApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        return MaterialApp(
          title: 'bClock',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigatorKey,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: provider.themeMode,
          locale: provider.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            PlinthStringsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const MainScreen(),
        );
      },
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The tray menu, outside the widget tree, follows the UI language.
    TrayService.instance.setStrings(AppLocalizations.of(context));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final theme = context.plinth;
    final l = AppLocalizations.of(context);

    final mini = provider.miniMode;
    final screens = [
      // The Clock tab sizes the window to its clock; not while mini mode
      // owns the window's size.
      ClockScreen(active: _currentIndex == 0 && !mini),
      const StopwatchScreen(),
      const TimerScreen(),
      const WorldClockScreen(),
      const AlarmScreen(),
    ];

    // Mini mode covers the app rather than replacing it: the tabs stay
    // alive underneath (Offstage), so nothing reloads on the way back.
    return Stack(
      children: [
        Offstage(offstage: mini, child: _app(provider, theme, l, screens)),
        if (mini)
          Positioned.fill(
            child: MiniClock(
              view: provider.clockView,
              digitalPosition: provider.digitalPosition,
              onExit: () => provider.setMiniMode(false),
            ),
          ),
      ],
    );
  }

  Widget _app(AppProvider provider, PlinthTheme theme, AppLocalizations l,
      List<Widget> screens) {
    return Scaffold(
      // Clip so a screen overflowing the compact window can't paint under
      // the transparent nav handle.
      body: ClipRect(
        child: IndexedStack(
          index: _currentIndex,
          children: screens,
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle — always visible, toggles nav
          GestureDetector(
            onTap: provider.toggleNav,
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Center(
                child: AnimatedRotation(
                  turns: provider.showNav ? 0 : 0.5,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeInOut,
                  child: Icon(
                    Icons.keyboard_arrow_down,
                    size: 18,
                    color: theme.textDisabled,
                  ),
                ),
              ),
            ),
          ),
          // Navigation bar — animated show / hide
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeInOut,
            child: provider.showNav
                ? NavigationBar(
                    selectedIndex: _currentIndex,
                    onDestinationSelected: (i) =>
                        setState(() => _currentIndex = i),
                    destinations: [
                      NavigationDestination(
                        icon: const Icon(Icons.access_time_outlined),
                        selectedIcon: const Icon(Icons.access_time_filled),
                        label: l.navClock,
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.timer_outlined),
                        selectedIcon: const Icon(Icons.timer),
                        label: l.navStopwatch,
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.hourglass_empty),
                        selectedIcon: const Icon(Icons.hourglass_full),
                        label: l.navTimer,
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.language_outlined),
                        selectedIcon: const Icon(Icons.language),
                        label: l.navWorld,
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.alarm_outlined),
                        selectedIcon: const Icon(Icons.alarm),
                        label: l.navAlarm,
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
