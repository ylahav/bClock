import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../app_version.dart';
import '../update_check.dart';
import 'package_identity.dart';

/// Singleton that connects the update check shared with bPlayer and bFiles
/// (`update_check.dart`; keep that file identical in all three apps) to
/// bClock's saved settings and its notice.
///
/// It only tells the user about a newer version and opens the download page.
/// The Microsoft Store build has none of this: the Store updates it.
class UpdateService extends ChangeNotifier {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  static const String _app = 'bClock';

  /// Whether this build checks for updates at all.
  bool get available => _available;
  bool _available = !isPackaged;

  @visibleForTesting
  set available(bool value) => _available = value;

  /// Asks the server once. Replaced in tests.
  @visibleForTesting
  Future<AppUpdate?> Function() fetch =
      () => fetchUpdate(app: _app, installed: appVersion);

  /// Opens a page in the user's browser. Replaced in tests.
  @visibleForTesting
  Future<void> Function(Uri page) openPage = (page) async {
    await launchUrl(page, mode: LaunchMode.externalApplication);
  };

  SharedPreferences? _prefs;

  late final UpdateWatcher _watcher = UpdateWatcher(
    app: _app,
    installed: appVersion,
    read: (key) => _prefs?.getString(key),
    write: (key, value) async => _prefs?.setString(key, value),
    onUpdate: _show,
    fetch: () => fetch(),
  );

  /// The newer version to tell the user about, or null for no notice.
  AppUpdate? get notice => _notice;
  AppUpdate? _notice;

  /// The setting "Check for new versions automatically".
  bool get enabled => _watcher.enabled;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
  }

  /// Starts the automatic check. Call after [load].
  void start() {
    if (_available) _watcher.start();
  }

  void stop() => _watcher.stop();

  Future<void> setEnabled(bool value) async {
    final saved = _watcher.setEnabled(value);
    notifyListeners(); // the new value reads back before it reaches the disk
    await saved;
  }

  /// "Check now": true if there is a newer version (now in [notice]), false
  /// if this is the latest. Throws [UpdateCheckException] if it can't tell.
  Future<bool> checkNow() async {
    final update = await _watcher.checkNow();
    _show(update);
    return update != null;
  }

  Future<void> download() => openPage(downloadPage(_app));

  /// Closes the notice; the next daily check may show it again.
  void closeNotice() => _show(null);

  /// Closes the notice until a version after this one is out.
  Future<void> skip() async {
    final update = _notice;
    if (update == null) return;
    _show(null);
    await _watcher.skip(update);
  }

  void _show(AppUpdate? update) {
    _notice = update;
    notifyListeners();
  }
}
