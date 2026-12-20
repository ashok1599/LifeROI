import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppReleaseInfo {
  final String version;
  final String tagName;
  final String downloadUrl;
  final int sizeBytes;
  final String notes;

  const AppReleaseInfo({
    required this.version,
    required this.tagName,
    required this.downloadUrl,
    required this.sizeBytes,
    required this.notes,
  });

  String get formattedSizeMb =>
      (sizeBytes / (1024 * 1024)).toStringAsFixed(1);
}

class AppUpdateCheckResult {
  final String installedVersion;
  final AppReleaseInfo? availableRelease;
  final String? error;

  const AppUpdateCheckResult({
    required this.installedVersion,
    this.availableRelease,
    this.error,
  });

  bool get hasUpdate => availableRelease != null;
}

/// Checks public GitHub Releases for newer LifeROI APKs and launches Android's
/// package installer via [FileProvider].
class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  static const MethodChannel _channel = MethodChannel('com.liferoi.app/updater');
  static const String _latestReleaseApi =
      'https://api.github.com/repos/ashok1599/LifeROI/releases/latest';
  static const String _lastCheckPref = 'app_update_last_check_v1';

  /// Silently checks GitHub Releases at most once every 24 hours.
  Future<AppUpdateCheckResult?> checkForUpdateIfDue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastIso = prefs.getString(_lastCheckPref);
      if (lastIso != null) {
        final last = DateTime.tryParse(lastIso);
        if (last != null && DateTime.now().difference(last).inHours < 24) {
          return null;
        }
      }
      await prefs.setString(_lastCheckPref, DateTime.now().toIso8601String());
      return checkForUpdate();
    } catch (_) {
      return null;
    }
  }

  Future<String> getInstalledVersion() async {
    try {
      final res = await _channel
          .invokeMapMethod<String, dynamic>('getInstalledVersion');
      final name = res?['versionName']?.toString().trim();
      if (name != null && name.isNotEmpty) return name;
    } catch (_) {}
    return '1.0.0';
  }

  /// Returns true when [remote] (e.g. `1.0.4`) is strictly newer than [local] (`1.0.0`).
  static bool isVersionNewer(String remote, String local) {
    final rParts = _parseParts(remote);
    final lParts = _parseParts(local);
    final len = rParts.length > lParts.length ? rParts.length : lParts.length;
    for (var i = 0; i < len; i++) {
      final r = i < rParts.length ? rParts[i] : 0;
      final l = i < lParts.length ? lParts[i] : 0;
      if (r > l) return true;
      if (r < l) return false;
    }
    return false;
  }

  static List<int> _parseParts(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^v', caseSensitive: false), '');
    final base = cleaned.split('+').first.split('-').first;
    return base
        .split('.')
        .map((p) => int.tryParse(p.trim()) ?? 0)
        .toList();
  }

  Future<AppUpdateCheckResult> checkForUpdate() async {
    final installed = await getInstalledVersion();
    try {
      final resp = await http
          .get(
            Uri.parse(_latestReleaseApi),
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 8));

      if (resp.statusCode == 404) {
        return AppUpdateCheckResult(
          installedVersion: installed,
          error: 'No GitHub Releases published yet.',
        );
      }
      if (resp.statusCode != 200) {
        return AppUpdateCheckResult(
          installedVersion: installed,
          error: 'Update check failed (HTTP ${resp.statusCode}).',
        );
      }

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final tag = (json['tag_name'] as String?) ?? '';
      final remoteVer = tag.replaceFirst(RegExp(r'^v', caseSensitive: false), '');
      final assets = (json['assets'] as List<dynamic>?) ?? const [];

      Map<String, dynamic>? apkAsset;
      for (final item in assets) {
        if (item is Map<String, dynamic> &&
            ((item['name'] as String?) ?? '').toLowerCase().endsWith('.apk')) {
          apkAsset = item;
          break;
        }
      }

      if (apkAsset == null) {
        return AppUpdateCheckResult(
          installedVersion: installed,
          error: 'Latest release has no APK asset yet.',
        );
      }

      if (!isVersionNewer(remoteVer, installed)) {
        return AppUpdateCheckResult(installedVersion: installed);
      }

      return AppUpdateCheckResult(
        installedVersion: installed,
        availableRelease: AppReleaseInfo(
          version: remoteVer,
          tagName: tag,
          downloadUrl: (apkAsset['browser_download_url'] as String?) ?? '',
          sizeBytes: (apkAsset['size'] as num?)?.toInt() ?? 0,
          notes: (json['body'] as String?) ?? '',
        ),
      );
    } catch (e) {
      return AppUpdateCheckResult(
        installedVersion: installed,
        error: 'Could not reach GitHub Releases: $e',
      );
    }
  }

  Future<({bool ok, bool needsPermission, String? error})> downloadAndInstall(
    AppReleaseInfo release, {
    void Function(double progress)? onProgress,
  }) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(release.downloadUrl));
      final streamed = await client.send(req).timeout(const Duration(seconds: 30));
      if (streamed.statusCode != 200) {
        return (
          ok: false,
          needsPermission: false,
          error: 'Download failed (HTTP ${streamed.statusCode}).',
        );
      }

      final dir = await getTemporaryDirectory();
      final apkFile = File('${dir.path}/liferoi_update.apk');
      final sink = apkFile.openWrite();

      final total = streamed.contentLength ?? release.sizeBytes;
      var received = 0;

      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0 && onProgress != null) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();

      final status = await _channel.invokeMethod<String>(
        'installApk',
        {'path': apkFile.path},
      );
      if (status == 'launched') {
        return (ok: true, needsPermission: false, error: null);
      }
      if (status == 'needs_permission') {
        return (
          ok: false,
          needsPermission: true,
          error:
              'Enable "Allow from this source" for TimeLine in Android Settings, then tap Update Now again.',
        );
      }
      return (
        ok: false,
        needsPermission: false,
        error: status?.replaceFirst('error:', '') ?? 'Unable to open installer.',
      );
    } catch (e) {
      return (
        ok: false,
        needsPermission: false,
        error: 'Update error: $e',
      );
    } finally {
      client.close();
    }
  }
}
