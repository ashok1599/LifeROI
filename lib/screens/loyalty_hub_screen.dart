import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/loyalty_models.dart';
import '../providers/loyalty_provider.dart';
import '../services/loyalty_engine_service.dart';

/// time — Merchant Counter Loyalty & WhatsApp Win-Back App:
/// 1. Overview (Venue + Live 60s Counter QR + ROI Stats + Counter Reward Redemption)
/// 2. Win-Back (Customer List + +1 Stamp + Add Guest + Personal WhatsApp + Slow-Hour Blast)
/// 3. Settings (Central Bot WhatsApp Number, Staff Join Venue, Demo Café, Clear Data)
class LoyaltyHubScreen extends StatefulWidget {
  const LoyaltyHubScreen({super.key});

  @override
  State<LoyaltyHubScreen> createState() => _LoyaltyHubScreenState();
}

class _LoyaltyHubScreenState extends State<LoyaltyHubScreen> {
  int _tabIndex = 0;
  String? _selectedVenueId;

  static const _titles = [
    'Overview',
    'Win-Back',
    'Settings',
  ];

  @override
  Widget build(BuildContext context) {
    return Consumer<LoyaltyProvider>(
      builder: (context, provider, _) {
        if (provider.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final screens = [
          _MerchantOverviewTab(
            provider: provider,
            selectedVenueId: _selectedVenueId,
            onSelectVenue: (id) => setState(() => _selectedVenueId = id),
            onOpenWinBack: () => setState(() => _tabIndex = 1),
          ),
          _WinBackTab(
            provider: provider,
            selectedVenueId: _selectedVenueId,
          ),
          provider.isCashierLocked
              ? _PinLockedTab(
                  onUnlock: () => _showUnlockPinDialog(context, provider),
                )
              : _SettingsTab(provider: provider),
        ];

        return Scaffold(
          appBar: AppBar(
            backgroundColor: const Color(0xFF080A0F),
            title: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/images/liferoi_logo.png',
                    width: 26,
                    height: 26,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'TimeLine · ${_titles[_tabIndex]}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              if (provider.hasOwnerPin)
                IconButton(
                  tooltip: provider.isCashierLocked
                      ? 'Unlock Owner Mode'
                      : 'Lock Cashier Mode',
                  icon: Icon(
                    provider.isCashierLocked
                        ? Icons.lock_outline_rounded
                        : Icons.lock_open_rounded,
                    color: provider.isCashierLocked
                        ? Colors.amber
                        : const Color(0xFF22F3A8),
                    size: 20,
                  ),
                  onPressed: () {
                    if (provider.isCashierLocked) {
                      _showUnlockPinDialog(context, provider);
                    } else {
                      provider.lockCashierMode();
                    }
                  },
                ),
              IconButton(
                tooltip: 'Sync Counters',
                icon: const Icon(Icons.sync_rounded, size: 20),
                onPressed: () async {
                  await provider.syncCloudCounters();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Synced with Cloud Firestore'),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          body: IndexedStack(
            index: _tabIndex,
            children: screens,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (i) => setState(() => _tabIndex = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.dashboard_rounded),
                label: 'Overview',
              ),
              NavigationDestination(
                icon: Icon(Icons.auto_mode_rounded),
                label: 'Win-Back',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_rounded),
                label: 'Settings',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MerchantOverviewTab extends StatefulWidget {
  final LoyaltyProvider provider;
  final String? selectedVenueId;
  final ValueChanged<String> onSelectVenue;
  final VoidCallback onOpenWinBack;

  const _MerchantOverviewTab({
    required this.provider,
    required this.selectedVenueId,
    required this.onSelectVenue,
    required this.onOpenWinBack,
  });

  @override
  State<_MerchantOverviewTab> createState() => _MerchantOverviewTabState();
}

class _MerchantOverviewTabState extends State<_MerchantOverviewTab> {
  final _redeemCtrl = TextEditingController();

  @override
  void dispose() {
    _redeemCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final venues = widget.provider.venues;
    final activeVenue = venues.isEmpty
        ? null
        : (venues.where((v) => v.id == widget.selectedVenueId).firstOrNull ??
            venues.first);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Your Business',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _showCreateVenueDialog(context),
              icon: const Icon(Icons.add_business_rounded, size: 18),
              label: const Text('New Venue'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (activeVenue == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          'assets/images/liferoi_logo.png',
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Turn 1-time visitors into regulars.',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Set up your café, gym, or salon to show a live WhatsApp check-in QR at the counter and win back inactive guests.',
                    style: TextStyle(fontSize: 13, color: Colors.white70),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _showCreateVenueDialog(context),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Create My Venue'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _showJoinVenueDialog(context),
                        icon: const Icon(Icons.group_add_rounded, size: 18),
                        label: const Text('Join as Staff'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: widget.provider.loadDemoData,
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: const Text('Load Demo Café'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          )
        else ...[
          if (venues.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: venues.map((v) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 10),
                    child: ChoiceChip(
                      label: Text(v.name),
                      selected: v.id == activeVenue.id,
                      onSelected: (_) => widget.onSelectVenue(v.id),
                    ),
                  );
                }).toList(),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: Color(0xFF22F3A8),
                        child: Icon(Icons.qr_code_2_rounded, color: Colors.black),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${activeVenue.name} · ${activeVenue.category}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              '${activeVenue.code} · ${activeVenue.stampsRequired} visits → ${activeVenue.rewardTitle}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white60,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        tooltip: 'Copy Venue Code',
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: activeVenue.code),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Copied ${activeVenue.code}')),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => _CounterQrDialog(
                          venue: activeVenue,
                          botWhatsAppNumber:
                              widget.provider.botWhatsAppNumber,
                        ),
                      ),
                      icon: const Icon(Icons.qr_code_2_rounded),
                      label: const Text('Show Counter QR for Customer'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _buildAnalyticsRow(activeVenue),
          if (!widget.provider.isCashierLocked) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _sendOwnerSummary(context, activeVenue),
                icon: const Icon(Icons.summarize_outlined, size: 18),
                label: const Text('Send Today’s Summary on WhatsApp'),
              ),
            ),
          ],
          _buildAtRiskBanner(activeVenue),
          _buildFeedbackAlerts(context, activeVenue),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Redeem Customer Reward at Counter',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Ask the customer for their code (e.g. RWD-XXXX or WB-XXXX) to verify & log the repeat visit.',
                    style: TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _redeemCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            hintText: 'Enter code (RWD-XXXX)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          final res = await widget.provider.redeemCode(
                            venueId: activeVenue.id,
                            redeemCode: _redeemCtrl.text,
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(res.message)),
                          );
                          if (res.ok) _redeemCtrl.clear();
                        },
                        child: const Text('Redeem'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAnalyticsRow(BusinessVenue venue) {
    final stats = widget.provider.analyticsForVenue(venue);
    final locked = widget.provider.isCashierLocked;
    return Row(
      children: [
        _StatTile(label: 'Customers', value: '${stats.totalCustomers}'),
        const SizedBox(width: 8),
        _StatTile(label: 'Repeat %', value: '${stats.repeatRatePercent}%'),
        const SizedBox(width: 8),
        _StatTile(label: 'Redeemed', value: '${stats.totalRedemptions}'),
        const SizedBox(width: 8),
        _StatTile(
          label: 'Recovered',
          value: locked ? '••••' : '₹${stats.estimatedRecoveredInr}',
        ),
      ],
    );
  }

  Future<void> _sendOwnerSummary(
    BuildContext context,
    BusinessVenue venue,
  ) async {
    final summary = widget.provider.buildOwnerSummaryText(venue);
    final digits = venue.merchantWhatsApp.replaceAll(RegExp(r'[^0-9]'), '');
    final uri = Uri.https(
      'wa.me',
      digits.isNotEmpty ? '/$digits' : '/',
      {'text': summary},
    );
    var launched = false;
    try {
      const ch = MethodChannel('com.liferoi.app/launcher');
      launched = await ch.invokeMethod<bool>('openUrl', {'url': uri.toString()}) ??
          false;
    } catch (_) {}
    if (!launched && context.mounted) {
      await Clipboard.setData(ClipboardData(text: summary));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Daily summary copied to clipboard')),
        );
      }
    }
  }

  Widget _buildAtRiskBanner(BusinessVenue venue) {
    final stats = widget.provider.analyticsForVenue(venue);
    if (stats.inactiveCount == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: InkWell(
        onTap: widget.onOpenWinBack,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.amber.withOpacity(0.12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.amber.withOpacity(0.4)),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.amber),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${stats.inactiveCount} regular${stats.inactiveCount == 1 ? '' : 's'} inactive ${venue.winBackDays}+ days (~₹${stats.atRiskInr} at risk) — Tap to win back',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.amber,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.amber),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeedbackAlerts(BuildContext context, BusinessVenue venue) {
    final alerts = widget.provider.feedbackAlerts
        .where((a) => a.venueId == venue.id)
        .take(3)
        .toList();
    if (alerts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Private Review Shield Alerts (1–3 ⭐)',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: Colors.redAccent,
                ),
              ),
              const SizedBox(height: 6),
              for (final a in alerts)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${a.customerName} · ${a.rating}⭐'),
                  subtitle: Text(
                    a.comment ?? a.customerPhone,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCreateVenueDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    var selectedTemplate = BusinessTemplate.presets.first;
    final rewardCtrl =
        TextEditingController(text: selectedTemplate.rewardTitle);
    final ticketCtrl =
        TextEditingController(text: '${selectedTemplate.avgTicketInr}');
    final waCtrl = TextEditingController();
    final reviewCtrl = TextEditingController();
    var stamps = selectedTemplate.stampsRequired;
    var winBackDays = selectedTemplate.winBackDays;
    var rolloverExtraStamps = true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Create Venue'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tap your business type (auto-fills offers):',
                  style: TextStyle(fontSize: 12, color: Colors.white60),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: BusinessTemplate.presets.map((tpl) {
                    final selected = tpl.category == selectedTemplate.category;
                    return ChoiceChip(
                      label: Text('${tpl.emoji} ${tpl.category}',
                          style: const TextStyle(fontSize: 11)),
                      selected: selected,
                      onSelected: (_) {
                        setDialogState(() {
                          selectedTemplate = tpl;
                          rewardCtrl.text = tpl.rewardTitle;
                          ticketCtrl.text = '${tpl.avgTicketInr}';
                          stamps = tpl.stampsRequired;
                          winBackDays = tpl.winBackDays;
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Shop / Venue Name'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: rewardCtrl,
                  decoration: const InputDecoration(labelText: 'Stamp Reward'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: ticketCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Avg Ticket (₹)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: waCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Merchant WhatsApp Number',
                    hintText: 'e.g. 9876543210',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: reviewCtrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Google Review Link (optional)',
                    hintText: 'https://g.page/r/...',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: stamps,
                  decoration:
                      const InputDecoration(labelText: 'Stamps for Reward'),
                  items: const [3, 4, 5, 7, 10]
                      .map((s) =>
                          DropdownMenuItem(value: s, child: Text('$s stamps')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => stamps = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: winBackDays,
                  decoration: const InputDecoration(
                      labelText: 'Win-Back Inactive Days'),
                  items: const [7, 10, 14, 21, 30]
                      .map((d) =>
                          DropdownMenuItem(value: d, child: Text('$d days')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => winBackDays = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<bool>(
                  value: rolloverExtraStamps,
                  decoration: const InputDecoration(
                    labelText: 'Extra Visits Before Redeem',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: true,
                      child: Text('Rollover extra stamps (Recommended)'),
                    ),
                    DropdownMenuItem(
                      value: false,
                      child: Text('Cap at target until redeemed'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setDialogState(() => rolloverExtraStamps = v);
                    }
                  },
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
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                final created = await widget.provider.createVenue(
                  name: nameCtrl.text,
                  category: selectedTemplate.category,
                  stampsRequired: stamps,
                  rewardTitle: rewardCtrl.text,
                  avgTicketInr: int.tryParse(ticketCtrl.text) ??
                      selectedTemplate.avgTicketInr,
                  winBackDays: winBackDays,
                  winBackOffer: selectedTemplate.winBackOffer,
                  merchantWhatsApp: waCtrl.text,
                  googleReviewUrl: reviewCtrl.text,
                  rolloverExtraStamps: rolloverExtraStamps,
                );
                widget.onSelectVenue(created.id);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showJoinVenueDialog(BuildContext context) async {
    final codeCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Join Venue as Staff'),
        content: TextField(
          controller: codeCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Venue Code (VEN-XXXXXX)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final res =
                  await widget.provider.joinVenueByCode(codeCtrl.text);
              if (res.venue != null) {
                widget.onSelectVenue(res.venue!.id);
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(res.message)),
                );
              }
            },
            child: const Text('Join'),
          ),
        ],
      ),
    );
  }
}

class _WinBackTab extends StatefulWidget {
  final LoyaltyProvider provider;
  final String? selectedVenueId;

  const _WinBackTab({
    required this.provider,
    required this.selectedVenueId,
  });

  @override
  State<_WinBackTab> createState() => _WinBackTabState();
}

class _WinBackTabState extends State<_WinBackTab> {
  static const MethodChannel _launcherChannel =
      MethodChannel('com.liferoi.app/launcher');

  final _blastCtrl = TextEditingController(text: '15% off today 3–6 PM');

  Future<void> _sendViaWhatsApp(
    BuildContext context,
    BusinessVenue venue,
    CustomerLoyaltyCard card,
  ) async {
    final digits = card.customerPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final phone = digits.length == 10 ? '91$digits' : digits;
    final offerText = card.hasActiveOffer
        ? '${card.activeOfferLabel} (Code: ${card.activeRedeemCode})'
        : venue.winBackOffer;
    final msg =
        'Hi ${card.customerName}! We miss you at ${venue.name}. Here is a special perk for your next visit: $offerText';
    final uri = Uri.https('wa.me', '/$phone', {'text': msg});

    var launched = false;
    try {
      launched = await _launcherChannel.invokeMethod<bool>(
            'openUrl',
            {'url': uri.toString()},
          ) ??
          false;
    } catch (_) {}

    if (!launched && context.mounted) {
      await Clipboard.setData(ClipboardData(text: msg));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('WhatsApp not available; copied message to clipboard'),
          ),
        );
      }
    }
  }

  Future<void> _sendViaSms(
    BuildContext context,
    BusinessVenue venue,
    CustomerLoyaltyCard card,
  ) async {
    final phone = card.customerPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    final offerText = card.hasActiveOffer
        ? '${card.activeOfferLabel} (Code: ${card.activeRedeemCode})'
        : '${card.stampsCount}/${venue.stampsRequired} stamps · ${venue.winBackOffer}';
    final msg = 'Hi ${card.customerName}! ${venue.name}: $offerText';
    final uri = Uri(scheme: 'sms', path: phone, queryParameters: {'body': msg});

    var launched = false;
    try {
      launched = await _launcherChannel.invokeMethod<bool>(
            'openUrl',
            {'url': uri.toString()},
          ) ??
          false;
    } catch (_) {}

    if (!launched && context.mounted) {
      await Clipboard.setData(ClipboardData(text: msg));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('SMS app unavailable; copied message to clipboard'),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _blastCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final venues = widget.provider.venues;
    final venue = venues.isEmpty
        ? null
        : (venues.where((v) => v.id == widget.selectedVenueId).firstOrNull ??
            venues.first);

    if (venue == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Create or load a venue in Overview first to manage win-back campaigns.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white60),
          ),
        ),
      );
    }

    final venueCards = widget.provider.cards
        .where((c) => c.venueId == venue.id)
        .toList();
    final campaigns = widget.provider.campaigns
        .where((c) => c.venueId == venue.id)
        .take(4)
        .toList();
    final now = DateTime.now();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Automated Win-Back Rule',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'Customers inactive for ${venue.winBackDays}+ days automatically receive "${venue.winBackOffer}".',
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      final sent = await widget.provider.runWinBackSweep(venue);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            sent > 0
                                ? 'Sent $sent win-back comeback offers!'
                                : 'No inactive customers (>=${venue.winBackDays}d) right now.',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.auto_mode_rounded, size: 18),
                    label: Text('Send ${venue.winBackDays}-Day Win-Back Offers'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Slow-Hour Flash Blast',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    ...BusinessTemplate.forCategory(venue.category)
                        .slowHourPresets,
                    ...BusinessTemplate.seasonalPresets,
                  ].map((preset) {
                    return ActionChip(
                      label: Text(preset, style: const TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _blastCtrl.text = preset,
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _blastCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Offer Text',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: () async {
                        final sent = await widget.provider.sendSlowHourBlast(
                          venue: venue,
                          offerText: _blastCtrl.text,
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content:
                                Text('Sent Slow-Hour Blast to $sent guests!'),
                          ),
                        );
                      },
                      child: const Text('Blast'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                InkWell(
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: widget.provider.quietHourReminder ??
                          const TimeOfDay(hour: 14, minute: 45),
                    );
                    if (picked != null) {
                      await widget.provider.setQuietHourReminder(picked);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Quiet-hour reminder set for ${picked.format(context)}',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const Icon(Icons.notifications_active_outlined,
                            size: 18, color: Color(0xFF22F3A8)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.provider.quietHourReminder != null
                                ? 'Quiet-hour reminder: ${widget.provider.quietHourReminder!.format(context)}'
                                : 'Set daily quiet-hour blast reminder',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                        if (widget.provider.quietHourReminder != null)
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 16),
                            onPressed: () =>
                                widget.provider.setQuietHourReminder(null),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                'Customers (${venueCards.length})',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _showQuickAddCustomerDialog(context, venue),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
              label: const Text('Add Guest'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (venueCards.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No customers yet. Customers appear here when they scan your Counter QR or when you add a guest.',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
            ),
          )
        else
          for (final c in venueCards) ...[
            Builder(
              builder: (context) {
                final daysAgo = now.difference(c.lastVisitAt).inDays;
                final isInactive = daysAgo >= venue.winBackDays;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: isInactive
                          ? Colors.amber.withOpacity(0.18)
                          : const Color(0xFF22F3A8).withOpacity(0.16),
                      child: Text(
                        c.customerName.isNotEmpty
                            ? c.customerName[0].toUpperCase()
                            : 'G',
                      ),
                    ),
                    title: Text(
                      '${c.customerName} (${c.customerPhone})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      '${c.stampsCount}/${venue.stampsRequired} stamps · ${daysAgo == 0 ? 'today' : '${daysAgo}d ago'}${c.hasActiveOffer ? ' · Code: ${c.activeRedeemCode}' : ''}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '+1 Stamp',
                          icon: const Icon(
                            Icons.add_circle_outline_rounded,
                            color: Color(0xFF60A5FA),
                            size: 20,
                          ),
                          onPressed: () async {
                            final res = await widget.provider.checkIn(
                              venueCode: venue.code,
                              customerPhone: c.customerPhone,
                              customerName: c.customerName,
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(res.message)),
                              );
                            }
                          },
                        ),
                        IconButton(
                          tooltip: 'Send on Personal WhatsApp',
                          icon: const Icon(
                            Icons.chat_rounded,
                            color: Color(0xFF22F3A8),
                            size: 20,
                          ),
                          onPressed: () =>
                              _sendViaWhatsApp(context, venue, c),
                        ),
                        IconButton(
                          tooltip: 'Send via SMS',
                          icon: const Icon(
                            Icons.sms_outlined,
                            color: Colors.white70,
                            size: 19,
                          ),
                          onPressed: () => _sendViaSms(context, venue, c),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        if (campaigns.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'Recent Campaigns',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 6),
          for (final cmp in campaigns)
            Text(
              '• ${cmp.title}: "${cmp.offerText}" (${cmp.sentCount} sent · ${DateFormat('MMM d').format(cmp.createdAt)})',
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
        ],
      ],
    );
  }

  Future<void> _showQuickAddCustomerDialog(
    BuildContext context,
    BusinessVenue venue,
  ) async {
    final phoneCtrl = TextEditingController();
    final nameCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Guest & +1 Stamp'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'WhatsApp Number'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Guest Name'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (phoneCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              final res = await widget.provider.checkIn(
                venueCode: venue.code,
                customerPhone: phoneCtrl.text,
                customerName: nameCtrl.text,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(res.message)),
                );
              }
            },
            child: const Text('Stamp'),
          ),
        ],
      ),
    );
  }
}

class _SettingsTab extends StatelessWidget {
  final LoyaltyProvider provider;

  const _SettingsTab({required this.provider});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.smart_toy_outlined,
                  color: Color(0xFF22F3A8),
                ),
                title: const Text('Central Bot WhatsApp Number'),
                subtitle: Text(
                  provider.botWhatsAppNumber.isEmpty
                      ? 'Not set · Tap to connect your Cloud API bot'
                      : '+${provider.botWhatsAppNumber} · Auto-stamps via QR',
                ),
                onTap: () => _showBotNumberDialog(context, provider),
              ),
              const Divider(height: 1, color: Colors.white10),
              ListTile(
                leading: const Icon(
                  Icons.lock_outline_rounded,
                  color: Color(0xFF22F3A8),
                ),
                title: const Text('Owner PIN (Cashier Lock)'),
                subtitle: Text(
                  provider.hasOwnerPin
                      ? 'Enabled · Protects Revenue & Settings from staff'
                      : 'Off · Tap to set a 4-digit Owner PIN',
                ),
                onTap: () => _showSetPinDialog(context, provider),
              ),
              const Divider(height: 1, color: Colors.white10),
              ListTile(
                leading: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Color(0xFF22F3A8),
                ),
                title: const Text('Load Demo Café & Customers'),
                subtitle: const Text(
                  'Adds Third Wave Coffee + an inactive 16d customer for testing',
                ),
                onTap: () async {
                  await provider.loadDemoData();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Demo café & customers loaded'),
                      ),
                    );
                  }
                },
              ),
              const Divider(height: 1, color: Colors.white10),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: Colors.redAccent),
                title: const Text('Clear Local Data'),
                subtitle: Text(
                  provider.hasOwnerPin
                      ? 'Owner PIN required · Removes all venues & cards'
                      : 'Removes all venues, cards, and campaigns',
                ),
                onTap: () => _confirmAndClearData(context, provider),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showBotNumberDialog(
    BuildContext context,
    LoyaltyProvider provider,
  ) async {
    final ctrl = TextEditingController(text: provider.botWhatsAppNumber);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Central Bot WhatsApp Number'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Bot WhatsApp Number',
            hintText: 'e.g. 919876543210',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await provider.setBotWhatsAppNumber(ctrl.text);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Bot WhatsApp number saved')),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmAndClearData(
    BuildContext context,
    LoyaltyProvider provider,
  ) async {
    final pinCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Local Data?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This permanently removes all local venues, stamp cards, and campaigns.',
              style: TextStyle(fontSize: 13),
            ),
            if (provider.hasOwnerPin) ...[
              const SizedBox(height: 12),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration: const InputDecoration(
                  labelText: 'Enter 4-digit Owner PIN',
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (provider.hasOwnerPin && !provider.verifyOwnerPin(pinCtrl.text)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Incorrect Owner PIN')),
        );
      }
      return;
    }
    await provider.clearAllData();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Local data cleared')),
      );
    }
  }

  Future<void> _showSetPinDialog(
    BuildContext context,
    LoyaltyProvider provider,
  ) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set 4-Digit Owner PIN'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 4,
          decoration: const InputDecoration(
            labelText: '4-digit PIN (leave blank to disable)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await provider.setOwnerPin(ctrl.text);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ctrl.text.trim().isEmpty
                          ? 'Owner PIN disabled'
                          : 'Owner PIN saved',
                    ),
                  ),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _PinLockedTab extends StatelessWidget {
  final VoidCallback onUnlock;

  const _PinLockedTab({required this.onUnlock});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline_rounded,
                size: 46, color: Colors.amber),
            const SizedBox(height: 12),
            const Text(
              'Cashier Mode Active',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'Enter the 4-digit Owner PIN to access Settings and Revenue.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.white60),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onUnlock,
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('Unlock Owner Mode'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;

  const _StatTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: Color(0xFF22F3A8),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 10, color: Colors.white60),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showUnlockPinDialog(
  BuildContext context,
  LoyaltyProvider provider,
) async {
  final pinCtrl = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Enter Owner PIN'),
      content: TextField(
        controller: pinCtrl,
        keyboardType: TextInputType.number,
        obscureText: true,
        maxLength: 4,
        decoration: const InputDecoration(labelText: '4-digit PIN'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final ok = provider.unlockWithPin(pinCtrl.text);
            Navigator.pop(ctx);
            if (!ok && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Incorrect Owner PIN')),
              );
            }
          },
          child: const Text('Unlock'),
        ),
      ],
    ),
  );
}

class _CounterQrDialog extends StatefulWidget {
  final BusinessVenue venue;
  final String botWhatsAppNumber;

  const _CounterQrDialog({
    required this.venue,
    this.botWhatsAppNumber = '',
  });

  @override
  State<_CounterQrDialog> createState() => _CounterQrDialogState();
}

class _CounterQrDialogState extends State<_CounterQrDialog> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uri = LoyaltyEngineService.instance.buildWhatsAppCheckInUri(
      widget.venue,
      dynamicToken: true,
      botNumberOverride: widget.botWhatsAppNumber,
      now: _now,
    );
    final secondsLeft = 60 - (_now.second % 60);
    final token = LoyaltyEngineService.instance.generateRotatingToken(
      widget.venue.code,
      now: _now,
    );

    return AlertDialog(
      title: Text(widget.venue.name),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: QrImageView(
                data: uri.toString(),
                version: QrVersions.auto,
                size: 200,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Live QR Token: $token · Refreshes in ${secondsLeft}s',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF22F3A8),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Customer scans with camera → opens WhatsApp → taps Send',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: uri.toString()));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Copied WhatsApp check-in link')),
            );
          },
          child: const Text('Copy Link'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
