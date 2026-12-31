/// The "is there a newer version?" check shared by bClock, bPlayer and bFiles.
///
/// Keep this file identical in all three apps. The rules are in update-check.md.
/// It uses only the Dart SDK. It never downloads or installs anything, and it
/// sends nothing about the user, the computer or the installed version.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A newer version that this computer can install.
class AppUpdate {
  const AppUpdate({required this.version, required this.notes});

  final String version;

  /// One line each, plain text, in English.
  final List<String> notes;
}

/// The check could not be completed: offline, or the answer made no sense.
class UpdateCheckException implements Exception {
  const UpdateCheckException(this.reason);

  final String reason;

  @override
  String toString() => 'UpdateCheckException: $reason';
}

/// The page to open in the browser for [app] ('bClock', 'bPlayer', 'bFiles').
/// Fixed here on purpose, so that a version file can never choose the link.
Uri downloadPage(String app) =>
    Uri.https('bonimba.co.il', '/download/${app.toLowerCase()}');

final _version = RegExp(
  r'^(\d{1,9})\.(\d{1,9})\.(\d{1,9})(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$',
);

bool _isPreRelease(String version) =>
    _version.firstMatch(version)?.group(4) != null;

/// Negative if [a] is older than [b], 0 if equal, positive if newer.
/// Semantic Versioning order: beta.3 < beta.10 < rc.1 < the final release.
/// Throws a [FormatException] if either is not a version.
int compareVersions(String a, String b) {
  final x = _version.firstMatch(a), y = _version.firstMatch(b);
  if (x == null) throw FormatException('Not a version', a);
  if (y == null) throw FormatException('Not a version', b);
  for (var i = 1; i <= 3; i++) {
    final c = int.parse(x.group(i)!).compareTo(int.parse(y.group(i)!));
    if (c != 0) return c;
  }
  final p = x.group(4), q = y.group(4);
  if (p == null || q == null) {
    return p == q ? 0 : (p == null ? 1 : -1);
  }
  final s = p.split('.'), t = q.split('.');
  for (var i = 0; i < s.length && i < t.length; i++) {
    final m = int.tryParse(s[i]), n = int.tryParse(t[i]);
    final c = m != null && n != null
        ? m.compareTo(n)
        : m != null
            ? -1
            : n != null
                ? 1
                : s[i].compareTo(t[i]);
    if (c != 0) return c;
  }
  return s.length.compareTo(t.length);
}

/// Asks bonimba.co.il once. Returns the newer version, or null when
/// [installed] is up to date. Throws [UpdateCheckException] if it can't tell.
Future<AppUpdate?> fetchUpdate({
  required String app,
  required String installed,
  String? os,
  Uri? source, // for tests only
  Duration timeout = const Duration(seconds: 15),
}) async {
  final client = HttpClient()
    ..connectionTimeout = timeout
    ..userAgent = 'bonimba-update-check';
  try {
    final body = await _read(
      client,
      source ??
          Uri.https('bonimba.co.il', '/updates/${app.toLowerCase()}.json'),
    ).timeout(timeout);
    return _parse(body, app, installed, os ?? Platform.operatingSystem);
  } on UpdateCheckException {
    rethrow;
  } on Exception catch (e) {
    throw UpdateCheckException('$e');
  } finally {
    client.close(force: true);
  }
}

Future<String> _read(HttpClient client, Uri source) async {
  final request = await client.getUrl(source);
  // The site answers unknown addresses with a redirect to its home page.
  request.followRedirects = false;
  final response = await request.close();
  if (response.statusCode != 200) {
    throw UpdateCheckException('HTTP ${response.statusCode}');
  }
  final bytes = <int>[];
  await for (final chunk in response) {
    bytes.addAll(chunk);
    if (bytes.length > 64 * 1024) {
      throw const UpdateCheckException('Answer too large');
    }
  }
  return utf8.decode(bytes);
}

AppUpdate? _parse(String body, String app, String installed, String os) {
  final json = jsonDecode(body);
  if (json
      case {
        'app': final String name,
        'version': final String version,
        'channel': final String channel,
        'files': final Map<String, dynamic> files,
      } when name == app) {
    if (compareVersions(version, installed) <= 0) return null;
    // Someone on a final release is never offered a beta or a test build.
    if ((_isPreRelease(version) || channel != 'stable') &&
        !_isPreRelease(installed)) {
      return null;
    }
    // Nothing to offer if this release has no package for this system.
    if (!files.keys.any((k) => k == os || k.startsWith('$os-'))) return null;
    final notes = json['notes'];
    return AppUpdate(
      version: version,
      notes: [
        if (notes is List)
          for (final n in notes.whereType<String>().take(10))
            n.length > 200 ? '${n.substring(0, 200)}…' : n,
      ],
    );
  }
  throw const UpdateCheckException('Not a version file for this app');
}

/// Runs the automatic check: shortly after start, then once a day.
///
/// There is no separate "am I online?" test. A check that fails is silent and
/// is tried again an hour later, so it happens soon after the computer connects.
class UpdateWatcher {
  UpdateWatcher({
    required this.app,
    required this.installed,
    required this.read,
    required this.write,
    required this.onUpdate,
    Future<AppUpdate?> Function()? fetch,
    DateTime Function()? now,
  })  : _fetch = fetch ?? (() => fetchUpdate(app: app, installed: installed)),
        _now = now ?? DateTime.now;

  final String app;

  /// The full version of this build, such as 0.1.0-beta.3.
  final String installed;

  /// Read and write the app's own settings. The keys start with `updates.`
  final String? Function(String key) read;
  final FutureOr<void> Function(String key, String value) write;

  /// Called by the automatic check when there is something to show.
  final void Function(AppUpdate update) onUpdate;

  final Future<AppUpdate?> Function() _fetch;
  final DateTime Function() _now;
  Timer? _first, _hourly;
  bool _busy = false;

  static const _every = Duration(hours: 24);

  /// The setting "Check for new versions automatically". On by default.
  bool get enabled => read('updates.enabled') != 'false';

  Future<void> setEnabled(bool value) async {
    await write('updates.enabled', '$value');
  }

  void start() {
    stop();
    _first = Timer(const Duration(seconds: 10), checkIfDue);
    _hourly = Timer.periodic(const Duration(hours: 1), (_) => checkIfDue());
  }

  void stop() {
    _first?.cancel();
    _hourly?.cancel();
  }

  /// Never throws. The timers call it; an app doesn't need to.
  Future<void> checkIfDue() async {
    if (_busy || !enabled) return;
    final last = DateTime.tryParse(read('updates.lastCheck') ?? '');
    if (last != null) {
      final age = _now().difference(last);
      if (!age.isNegative && age < _every) return;
    }
    _busy = true;
    try {
      final update = await _fetch();
      await _checked();
      if (update != null &&
          enabled &&
          update.version != read('updates.skipped')) {
        onUpdate(update);
      }
    } on Exception catch (_) {
      // Offline or the site is down. The next hourly round tries again.
    } finally {
      _busy = false;
    }
  }

  /// For the "Check now" button. Works with the setting off, and reports a
  /// skipped version too. Throws [UpdateCheckException] if it can't tell.
  Future<AppUpdate?> checkNow() async {
    final update = await _fetch();
    await _checked();
    return update;
  }

  /// "Skip this version": no more notices until a newer one is out.
  Future<void> skip(AppUpdate update) async {
    await write('updates.skipped', update.version);
  }

  Future<void> _checked() async {
    await write('updates.lastCheck', _now().toUtc().toIso8601String());
  }
}
