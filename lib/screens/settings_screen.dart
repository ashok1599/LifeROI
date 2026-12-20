import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/life_bucket.dart';
import '../providers/life_roi_provider.dart';
import '../services/api_gateway_client.dart';
import '../services/app_update_service.dart';
import '../services/auth_service.dart';
import '../services/biometric_privacy_service.dart';
import '../services/firestore_sync_service.dart';
import '../services/gemini_insights_service.dart';
import '../services/if_then_rule_service.dart';
import '../services/notification_service.dart';
import '../services/sync_orchestrator.dart';
import '../services/usage_stats_service.dart';
import '../services/wifi_awareness_service.dart';
import 'saved_places_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _apiKeyController = TextEditingController();
  final _gatewayUrlController = TextEditingController();
  bool _saved = false;
  bool _obscureKey = true;
  bool _gatewayEnabled = true;
  bool _firestoreEnabled = true;
  bool _biometricEnabled = false;
  bool _biometricAvailable = false;
  bool _sensitiveLockEnabled = false;
  bool _wifiSaverEnabled = true;
  String? _currentWifiSsid;
  int _pendingSyncCount = 0;
  bool _dailyReminders = true;
  bool? _gatewayHealthy;
  String? _firestoreStatus;
  bool _firestoreOk = false;
  String _nickname = '';
  IfThenRule _ifThenRule = IfThenRule.defaultRule;
  SocialUsageSummary _usageSummary =
      const SocialUsageSummary(hasPermission: false);
  bool _batteryAllowed = false;
  bool _notificationsAllowed = false;
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: _refreshPermissions);
    _loadKey();
    _loadGateway();
    _loadFirestore();
    _loadBiometrics();
    _loadSensitiveAndWifi();
    _loadDailyReminders();
    _loadIfThenRule();
    _loadNickname();
    _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    try {
      final usage = await UsageStatsService.instance.getSocialUsageSummary();
      var bat = false;
      var notif = false;
      try {
        bat = await Permission.ignoreBatteryOptimizations.isGranted;
        notif = await Permission.notification.isGranted;
      } catch (_) {}
      if (mounted) {
        setState(() {
          _usageSummary = usage;
          _batteryAllowed = bat;
          _notificationsAllowed = notif;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadNickname() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('profile_display_name')?.trim() ?? '';
    if (mounted) setState(() => _nickname = name);
  }

  Future<void> _loadBiometrics() async {
    final enabled = await AuthService.instance.isBiometricEnabled();
    final available = await AuthService.instance.isBiometricAvailable();
    if (mounted) {
      setState(() {
        _biometricEnabled = enabled;
        _biometricAvailable = available;
      });
    }
  }

  Future<void> _loadFirestore() async {
    final enabled = await FirestoreSyncService.instance.isEnabled();
    if (mounted) {
      setState(() => _firestoreEnabled = enabled);
    }
  }

  Future<void> _loadIfThenRule() async {
    final rule = await IfThenRuleService.instance.loadRule();
    if (mounted) setState(() => _ifThenRule = rule);
  }

  Future<void> _loadKey() async {
    final key = await GeminiInsightsService.instance.getApiKey();
    if (key != null && mounted) {
      _apiKeyController.text = key;
    }
  }

  Future<void> _loadGateway() async {
    final url = await ApiGatewayClient.instance.getBaseUrl();
    final enabled = await ApiGatewayClient.instance.isEnabled();
    if (mounted) {
      setState(() {
        _gatewayUrlController.text = url;
        _gatewayEnabled = enabled;
      });
    }
  }

  Future<void> _loadDailyReminders() async {
    final enabled = await NotificationService.instance.isDailyCheckInsEnabled();
    if (mounted) setState(() => _dailyReminders = enabled);
  }

  Future<void> _loadSensitiveAndWifi() async {
    final lock = await BiometricPrivacyService.instance.isLockEnabled();
    final wifiOn = await WifiAwarenessService.instance.isEnabled();
    final ssid = await WifiAwarenessService.instance.getCurrentSsid();
    await SyncOrchestrator.instance.refreshPendingCount();
    if (mounted) {
      setState(() {
        _sensitiveLockEnabled = lock;
        _wifiSaverEnabled = wifiOn;
        _currentWifiSsid = ssid;
        _pendingSyncCount = SyncOrchestrator.instance.pendingCount;
      });
    }
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _apiKeyController.dispose();
    _gatewayUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LifeRoiProvider>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Color(0xFF22F3A8),
                ),
                title: const Text(
                  'Auto-Pilot Mode',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Automatically log places & keep daily reminders on',
                ),
                value: provider.autoPilotEnabled,
                onChanged: (val) => provider.setAutoPilotEnabled(val),
              ),
              const Divider(height: 1, color: Colors.white10),
              SwitchListTile(
                secondary: const Icon(Icons.alarm_on_rounded),
                title: const Text('Daily Check-In Reminder'),
                subtitle: const Text(
                  'Gentle daily nudge to review your time & keep your streak',
                ),
                value: _dailyReminders,
                onChanged: (val) async {
                  await NotificationService.instance
                      .setDailyCheckInsEnabled(val);
                  if (mounted) setState(() => _dailyReminders = val);
                },
              ),
              const Divider(height: 1, color: Colors.white10),
              ListTile(
                leading: const Icon(Icons.rule_rounded),
                title: const Text('My If-Then Trigger'),
                subtitle: Text(
                  _ifThenRule.enabled
                      ? _ifThenRule.summary
                      : 'Tap to set a personal nudge rule',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _showIfThenDialog,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Permissions',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.phone_android_rounded),
                title: const Text('Screen-Time Insights'),
                subtitle: Text(
                  _usageSummary.hasPermission
                      ? 'Enabled · ${_usageSummary.formattedHours}h social/video in last 24h'
                      : 'Disabled · Tap Allow and enable TimeLine',
                ),
                trailing: _PermissionStatusButton(
                  granted: _usageSummary.hasPermission,
                  onPressed: () =>
                      UsageStatsService.instance.openUsageSettings(),
                ),
              ),
              const Divider(height: 1, color: Colors.white10),
              ListTile(
                leading: const Icon(Icons.battery_saver_rounded),
                title: const Text('Keep Running in Background'),
                subtitle: Text(
                  _batteryAllowed
                      ? 'Enabled · Unrestricted background tracking'
                      : 'Disabled · Prevent battery saver from pausing tracking',
                ),
                trailing: _PermissionStatusButton(
                  granted: _batteryAllowed,
                  onPressed: () async {
                    final status = await Permission
                        .ignoreBatteryOptimizations
                        .request();
                    await _refreshPermissions();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            status.isGranted
                                ? 'Unrestricted background tracking enabled'
                                : 'You can enable unrestricted battery in Android Settings',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ),
              const Divider(height: 1, color: Colors.white10),
              ListTile(
                leading: const Icon(Icons.notifications_active_rounded),
                title: const Text('Notifications'),
                subtitle: Text(
                  _notificationsAllowed
                      ? 'Enabled · Mood check-ins & nudges active'
                      : 'Disabled · Quick mood check-ins & nudges',
                ),
                trailing: _PermissionStatusButton(
                  granted: _notificationsAllowed,
                  onPressed: () async {
                    await NotificationService.instance.requestPermissions();
                    await _refreshPermissions();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Notifications updated'),
                        ),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Places & Data',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.place_rounded),
                title: const Text('Saved Places'),
                subtitle: Text(
                  '${provider.knownPlaces.length} auto-tagged spots',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SavedPlacesScreen(),
                  ),
                ),
              ),
              const Divider(height: 1, color: Colors.white10),
              ListTile(
                leading: const Icon(Icons.auto_awesome),
                title: const Text('Load 7-Day Demo Data'),
                subtitle: const Text('Try the app with a sample week'),
                onTap: () async {
                  await provider.loadDemoData();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Sample week loaded')),
                    );
                  }
                },
              ),
              const Divider(height: 1, color: Colors.white10),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.amberAccent,
                ),
                title: const Text('Clear Demo Data'),
                subtitle: const Text(
                  'Removes only seeded demo stays and places',
                ),
                onTap: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Clear Demo Data?'),
                      content: const Text(
                        'This removes only seeded sample stays, trips, and places. Your real tracked data is preserved.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.amberAccent.shade700,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Clear Demo'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true) return;
                  await provider.clearDemoData();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Demo data cleared')),
                    );
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Account & Biometric Lock',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: const Text('Nickname'),
                subtitle: Text(
                  _nickname.isNotEmpty
                      ? '$_nickname (shown on Duo & Wrapped)'
                      : 'Tap to set your display name',
                ),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: () => _editNickname(provider),
              ),
              const Divider(height: 1, color: Colors.white10),
              ListTile(
                leading: const Icon(Icons.account_circle_rounded),
                title: Text(
                  AuthService.instance.isSignedInWithGoogle
                      ? (AuthService.instance.currentUser?.email ??
                          'Google Account')
                      : 'Offline / Guest Mode',
                ),
                subtitle: Text(
                  AuthService.instance.isSignedInWithGoogle
                      ? 'Synced to your private Firebase Firestore'
                      : 'Sign in with Google to back up to Firebase',
                ),
                trailing: AuthService.instance.isSignedInWithGoogle
                    ? OutlinedButton(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await AuthService.instance.signOut();
                          if (mounted) {
                            setState(() {});
                            messenger.showSnackBar(
                              const SnackBar(content: Text('Signed out')),
                            );
                          }
                        },
                        child: const Text('Sign Out'),
                      )
                    : FilledButton.tonal(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final res =
                              await AuthService.instance.signInWithGoogle();
                          if (res.user != null) {
                            await provider.loadLast30Days();
                          }
                          if (mounted) {
                            setState(() {});
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  res.user != null
                                      ? 'Signed in as ${res.user!.email ?? 'Google User'}'
                                      : (res.error ?? 'Sign-in failed'),
                                ),
                              ),
                            );
                          }
                        },
                        child: const Text('Google Sign-In'),
                      ),
              ),
              const Divider(height: 1, color: Colors.white10),
              SwitchListTile(
                secondary: const Icon(Icons.fingerprint_rounded),
                title: const Text('Biometric App Lock'),
                subtitle: Text(
                  _biometricAvailable
                      ? 'Require fingerprint or face unlock on launch'
                      : 'No biometric hardware detected on this device',
                ),
                value: _biometricEnabled,
                onChanged: !_biometricAvailable
                    ? null
                    : (val) async {
                        final messenger = ScaffoldMessenger.of(context);
                        if (val) {
                          final verified = await AuthService.instance
                              .authenticateWithBiometrics(
                            reason: 'Confirm biometrics to enable app lock',
                          );
                          if (!verified) {
                            if (mounted) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Biometric verification failed'),
                                ),
                              );
                            }
                            return;
                          }
                        }
                        await AuthService.instance.setBiometricEnabled(val);
                        if (mounted) {
                          setState(() => _biometricEnabled = val);
                        }
                      },
              ),
              const Divider(height: 1, color: Colors.white10),
              SwitchListTile(
                secondary: const Icon(Icons.shield_outlined),
                title: const Text('Lock Map, Mirror & Ask'),
                subtitle: const Text(
                  'Require biometrics/PIN to open private insights',
                ),
                value: _sensitiveLockEnabled,
                onChanged: (val) async {
                  await BiometricPrivacyService.instance.setLockEnabled(val);
                  if (mounted) setState(() => _sensitiveLockEnabled = val);
                },
              ),
              const Divider(height: 1, color: Colors.white10),
              SwitchListTile(
                secondary: const Icon(Icons.wifi_rounded),
                title: const Text('Wi-Fi Battery Saver'),
                subtitle: Text(
                  _currentWifiSsid != null
                      ? 'Connected: $_currentWifiSsid · Skip GPS on known Wi-Fi'
                      : 'Pause high-accuracy GPS when on a bound place Wi-Fi',
                ),
                value: _wifiSaverEnabled,
                onChanged: (val) async {
                  await WifiAwarenessService.instance.setEnabled(val);
                  if (mounted) setState(() => _wifiSaverEnabled = val);
                },
              ),
              if (_currentWifiSsid != null && provider.knownPlaces.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.link_rounded),
                  title: Text('Bind "$_currentWifiSsid" to a Place'),
                  subtitle: const Text(
                    'Tap to link this Wi-Fi to Home or Work for zero-drain stays',
                  ),
                  onTap: () async {
                    final chosen = await showDialog<String>(
                      context: context,
                      builder: (ctx) => SimpleDialog(
                        title: Text('Bind "$_currentWifiSsid" to:'),
                        children: provider.knownPlaces
                            .map(
                              (p) => SimpleDialogOption(
                                onPressed: () => Navigator.pop(ctx, p.id),
                                child: Text('${p.name} (${p.bucket.shortLabel})'),
                              ),
                            )
                            .toList(),
                      ),
                    );
                    if (chosen != null) {
                      await WifiAwarenessService.instance.bindWifiToPlace(
                        chosen,
                        _currentWifiSsid!,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Bound $_currentWifiSsid to place'),
                          ),
                        );
                      }
                    }
                  },
                ),
              const Divider(height: 1, color: Colors.white10),
              ListTile(
                leading: const Icon(Icons.sync_rounded),
                title: const Text('Offline Sync Outbox'),
                subtitle: Text(
                  _pendingSyncCount == 0
                      ? 'All local edits synced'
                      : '$_pendingSyncCount pending edits queued',
                ),
                trailing: TextButton(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final flushed =
                        await SyncOrchestrator.instance.flushPending();
                    await SyncOrchestrator.instance.refreshPendingCount();
                    if (mounted) {
                      setState(() {
                        _pendingSyncCount =
                            SyncOrchestrator.instance.pendingCount;
                      });
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            flushed > 0
                                ? 'Synced $flushed queued items'
                                : 'Sync queue checked',
                          ),
                        ),
                      );
                    }
                  },
                  child: const Text('Sync Now'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Cloud Firestore (Spark Plan)',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Firestore Cloud Backup'),
                  subtitle: const Text(
                    'Free Spark plan sync with offline SQLite fallback',
                  ),
                  value: _firestoreEnabled,
                  onChanged: (val) async {
                    await FirestoreSyncService.instance.setEnabled(val);
                    if (mounted) {
                      setState(() {
                        _firestoreEnabled = val;
                        _firestoreStatus = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.cloud_done_rounded),
                      label: const Text('Test & Sync Firestore'),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final res = await FirestoreSyncService.instance
                            .checkConnection();
                        if (res.ok) {
                          await provider.loadLast30Days();
                        }
                        if (mounted) {
                          setState(() {
                            _firestoreOk = res.ok;
                            _firestoreStatus = res.message;
                          });
                          messenger.showSnackBar(
                            SnackBar(content: Text(res.message)),
                          );
                        }
                      },
                    ),
                    const SizedBox(width: 12),
                    if (_firestoreStatus != null)
                      Expanded(
                        child: Text(
                          _firestoreStatus!,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _firestoreOk
                                ? const Color(0xFF22F3A8)
                                : Colors.amberAccent,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'App Updates (GitHub Releases)',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.system_update_rounded, color: Color(0xFF22F3A8)),
            title: const Text('Check for App Updates'),
            subtitle: const Text('Auto-built from ashok1599/LifeROI'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _checkForAppUpdate(context),
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Ask My Week (AI)',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _apiKeyController,
          obscureText: _obscureKey,
          decoration: InputDecoration(
            labelText: 'Gemini API Key',
            hintText: 'Paste your key',
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(
                    _obscureKey
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                  ),
                  tooltip: _obscureKey ? 'Show key' : 'Hide key',
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
                IconButton(
                  icon: Icon(_saved ? Icons.check_circle : Icons.save_rounded),
                  tooltip: 'Save key',
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await GeminiInsightsService.instance
                        .setApiKey(_apiKeyController.text);
                    if (mounted) {
                      setState(() => _saved = true);
                      messenger.showSnackBar(
                        const SnackBar(content: Text('API key saved')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text(
            'Advanced',
            style: TextStyle(fontSize: 14, color: Colors.white60),
          ),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Cloud Sync'),
              value: _gatewayEnabled,
              onChanged: (val) async {
                await ApiGatewayClient.instance.setEnabled(val);
                if (mounted) {
                  setState(() {
                    _gatewayEnabled = val;
                    _gatewayHealthy = null;
                  });
                }
              },
            ),
            TextField(
              controller: _gatewayUrlController,
              decoration: InputDecoration(
                labelText: 'Sync Server URL',
                hintText: ApiGatewayClient.defaultBaseUrl,
                suffixIcon: IconButton(
                  icon: const Icon(Icons.save_rounded),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await ApiGatewayClient.instance
                        .setBaseUrl(_gatewayUrlController.text);
                    if (mounted) {
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Sync URL saved')),
                      );
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('Sync Now'),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await ApiGatewayClient.instance
                        .setBaseUrl(_gatewayUrlController.text);
                    await provider.loadLast30Days();
                    final ok = await ApiGatewayClient.instance.checkHealth();
                    if (mounted) {
                      setState(() => _gatewayHealthy = ok);
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            ok ? 'Synced' : 'Offline — saved on phone',
                          ),
                        ),
                      );
                    }
                  },
                ),
                const SizedBox(width: 12),
                if (_gatewayHealthy != null)
                  Text(
                    _gatewayHealthy! ? 'Connected' : 'Offline',
                    style: TextStyle(
                      color: _gatewayHealthy!
                          ? const Color(0xFF22F3A8)
                          : Colors.amberAccent,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ],
    );
  }

  Future<void> _checkForAppUpdate(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Checking GitHub Releases for updates…')),
    );
    final res = await AppUpdateService.instance.checkForUpdate();
    if (!context.mounted) return;
    messenger.hideCurrentSnackBar();

    if (res.error != null) {
      messenger.showSnackBar(SnackBar(content: Text(res.error!)));
      return;
    }

    final release = res.availableRelease;
    if (release == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('You are on the latest version (v${res.installedVersion}).'),
        ),
      );
      return;
    }

    showDialog<void>(
      context: context,
      builder: (ctx) {
        var downloading = false;
        var progress = 0.0;
        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: Text('Update Available: v${release.version}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Installed: v${res.installedVersion} → New: v${release.version} (${release.formattedSizeMb} MB)',
                  style: const TextStyle(fontSize: 13),
                ),
                if (downloading) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: progress > 0 ? progress : null),
                  const SizedBox(height: 6),
                  Text(
                    'Downloading ${(progress * 100).round()}%…',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ],
              ],
            ),
            actions: [
              if (!downloading)
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Later'),
                ),
              FilledButton(
                onPressed: downloading
                    ? null
                    : () async {
                        setDialogState(() => downloading = true);
                        final installRes = await AppUpdateService.instance
                            .downloadAndInstall(
                          release,
                          onProgress: (p) {
                            if (ctx.mounted) {
                              setDialogState(() => progress = p);
                            }
                          },
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        if (!installRes.ok) {
                          messenger.showSnackBar(
                            SnackBar(
                              duration: const Duration(seconds: 6),
                              content: Text(
                                installRes.error ??
                                    'Could not launch installer. Allow "Install unknown apps" for TimeLine.',
                              ),
                            ),
                          );
                        }
                      },
                child: Text(downloading ? 'Downloading…' : 'Update Now'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editNickname(LifeRoiProvider provider) async {
    final ctrl = TextEditingController(text: _nickname);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Nickname'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nickname',
            hintText: 'e.g. Alex',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final next = ctrl.text.trim();
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('profile_display_name', next);
              if (mounted) setState(() => _nickname = next);
              if (ctx.mounted) Navigator.pop(ctx);
              await provider.loadLast30Days();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showIfThenDialog() {
    var enabled = _ifThenRule.enabled;
    var bucket = _ifThenRule.bucket;
    var minMins = _ifThenRule.minMinutes;
    var afterHour = _ifThenRule.afterHour;
    final ctrl = TextEditingController(text: _ifThenRule.suggestion);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('My If-Then Trigger'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Rule'),
                  value: enabled,
                  onChanged: (v) => setState(() => enabled = v),
                ),
                const SizedBox(height: 8),
                const Text('When I am at:', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: LifeBucket.coreBuckets.map((b) {
                    return ChoiceChip(
                      label: Text(b.shortLabel),
                      selected: bucket == b,
                      onSelected: (_) => setState(() => bucket = b),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                const Text('For longer than:', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [60, 90, 120].map((m) {
                    return ChoiceChip(
                      label: Text('${m}m'),
                      selected: minMins == m,
                      onSelected: (_) => setState(() => minMins = m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                const Text('Time of day:', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    (0, 'Anytime'),
                    (18, 'After 6 PM'),
                    (20, 'After 8 PM'),
                  ].map((opt) {
                    return ChoiceChip(
                      label: Text(opt.$2),
                      selected: afterHour == opt.$1,
                      onSelected: (_) => setState(() => afterHour = opt.$1),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  decoration: const InputDecoration(
                    labelText: 'Suggest this activity',
                    hintText: 'e.g. Reading / 15-Min Walk',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final next = IfThenRule(
                  enabled: enabled,
                  bucket: bucket,
                  minMinutes: minMins,
                  afterHour: afterHour,
                  suggestion: ctrl.text.trim().isEmpty
                      ? '15-Min Walk or Reading'
                      : ctrl.text.trim(),
                );
                await IfThenRuleService.instance.saveRule(next);
                if (mounted) {
                  this.setState(() => _ifThenRule = next);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionStatusButton extends StatelessWidget {
  final bool granted;
  final VoidCallback onPressed;

  const _PermissionStatusButton({
    required this.granted,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    if (granted) {
      return InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF22F3A8).withOpacity(0.14),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFF22F3A8).withOpacity(0.45),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.check_circle_rounded,
                size: 14,
                color: Color(0xFF22F3A8),
              ),
              SizedBox(width: 4),
              Text(
                'Enabled',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF22F3A8),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return OutlinedButton(
      onPressed: onPressed,
      child: const Text('Allow'),
    );
  }
}
