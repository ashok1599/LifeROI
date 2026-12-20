import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Maps known places (e.g. Home, Work) to Wi-Fi SSIDs so background tracking
/// can avoid unnecessary high-accuracy GPS polling when stationary on known Wi-Fi.
class WifiAwarenessService {
  WifiAwarenessService._();
  static final WifiAwarenessService instance = WifiAwarenessService._();

  static const MethodChannel _channel = MethodChannel('com.liferoi.app/wifi');
  static const String _bindingsKey = 'wifi_place_bindings_v1';
  static const String _enabledKey = 'wifi_battery_saver_enabled';

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_enabledKey) ?? true;
  }

  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, enabled);
  }

  /// Returns the connected Wi-Fi SSID (without surrounding quotes), or null
  /// if not connected, permission is missing, or on unsupported platforms.
  Future<String?> getCurrentSsid() async {
    try {
      final raw = await _channel.invokeMethod<String>('getCurrentSsid');
      if (raw == null) return null;
      final cleaned = raw.replaceAll('"', '').trim();
      if (cleaned.isEmpty ||
          cleaned.toLowerCase() == '<unknown ssid>' ||
          cleaned.toLowerCase() == 'unknown') {
        return null;
      }
      return cleaned;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>> getBindings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_bindingsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> bindWifiToPlace(String placeId, String ssid) async {
    final cleanSsid = ssid.replaceAll('"', '').trim();
    if (cleanSsid.isEmpty) return;
    final bindings = await getBindings();
    bindings[placeId] = cleanSsid;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_bindingsKey, jsonEncode(bindings));
  }

  Future<void> unbindPlace(String placeId) async {
    final bindings = await getBindings();
    if (bindings.remove(placeId) != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_bindingsKey, jsonEncode(bindings));
    }
  }

  /// Returns the bound `knownPlaceId` if the device is currently on a bound Wi-Fi.
  Future<String?> getMatchedPlaceIdForCurrentWifi() async {
    if (!await isEnabled()) return null;
    final ssid = await getCurrentSsid();
    if (ssid == null) return null;
    final bindings = await getBindings();
    for (final entry in bindings.entries) {
      if (entry.value.toLowerCase() == ssid.toLowerCase()) {
        return entry.key;
      }
    }
    return null;
  }
}
