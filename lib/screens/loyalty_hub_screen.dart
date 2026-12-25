import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/loyalty_models.dart';
import '../providers/loyalty_provider.dart';
import '../services/loyalty_engine_service.dart';
import 'admin_console_screen.dart';

/// TimeLine — Simplified, Commercially Viable Merchant Loyalty App:
/// 1. Counter Tab: Show Counter QR, Redeem Code, ROI Proof (Recovered vs ₹999/mo)
/// 2. Customers Tab: Inactive regulars alert + 1-tap WhatsApp / SMS / +1 Stamp
/// 3. Gear Icon (Settings): Bot WhatsApp, Owner PIN, Join as Staff, Demo Café, Clear Data
class LoyaltyHubScreen extends StatefulWidget {
  const LoyaltyHubScreen({super.key});

  @override
  State<LoyaltyHubScreen> createState() => _LoyaltyHubScreenState();
}

class _LoyaltyHubScreenState extends State<LoyaltyHubScreen> {
  int _tabIndex = 0;
  String? _selectedVenueId;

  @override
  Widget build(BuildContext context) {
    return Consumer<LoyaltyProvider>(
      builder: (context, provider, _) {
        if (provider.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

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
                    _tabIndex == 0 ? 'TimeLine · Counter' : 'TimeLine · Customers',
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
                tooltip: 'Sync Cloud',
                icon: const Icon(Icons.sync_rounded, size: 20),
                onPressed: () async {
                  await provider.syncCloudCounters();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Synced latest check-ins')),
                  );
                },
              ),
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings_outlined, size: 20),
                onPressed: () {
                  if (provider.isCashierLocked) {
                    _showUnlockPinDialog(context, provider);
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _SettingsScreen(provider: provider),
                    ),
                  );
                },
              ),
            ],
          ),
          body: IndexedStack(
            index: _tabIndex,
            children: [
              _CounterTab(
                provider: provider,
                selectedVenueId: _selectedVenueId,
                onSelectVenue: (id) => setState(() => _selectedVenueId = id),
                onOpenCustomers: () => setState(() => _tabIndex = 1),
              ),
              _CustomersTab(
                provider: provider,
                selectedVenueId: _selectedVenueId,
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (i) => setState(() => _tabIndex = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.qr_code_2_rounded),
                label: 'Counter',
              ),
              NavigationDestination(
                icon: Icon(Icons.people_alt_outlined),
                label: 'Customers',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CounterTab extends StatefulWidget {
  final LoyaltyProvider provider;
  final String? selectedVenueId;
  final ValueChanged<String> onSelectVenue;
  final VoidCallback onOpenCustomers;

  const _CounterTab({
    required this.provider,
    required this.selectedVenueId,
    required this.onSelectVenue,
    required this.onOpenCustomers,
  });

  @override
  State<_CounterTab> createState() => _CounterTabState();
}

class _CounterTabState extends State<_CounterTab> {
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

    if (activeVenue == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          'assets/images/liferoi_logo.png',
                          width: 42,
                          height: 42,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Bring regulars back on WhatsApp.',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '14-Day Free Pilot · Customers scan your Counter QR to collect stamps on WhatsApp and get automatic comeback offers.',
                    style: TextStyle(fontSize: 13, color: Colors.white70),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _showCreateVenueDialog(context),
                      icon: const Icon(Icons.add_business_rounded),
                      label: const Text('Set Up My Shop (30 sec)'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _showJoinVenueDialog(context),
                        icon: const Icon(Icons.group_add_rounded, size: 18),
                        label: const Text('Join as Staff'),
                      ),
                      TextButton.icon(
                        onPressed: widget.provider.loadDemoData,
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: const Text('Load Demo Café'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final stats = widget.provider.analyticsForVenue(activeVenue);
    final locked = widget.provider.isCashierLocked;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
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
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activeVenue.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                            ),
                          ),
                          Text(
                            '${activeVenue.stampsRequired} visits → ${activeVenue.rewardTitle} (${activeVenue.code})',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_business_outlined, size: 20),
                      tooltip: 'New Venue',
                      onPressed: () => _showCreateVenueDialog(context),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => _CounterQrDialog(
                            venue: activeVenue,
                            botWhatsAppNumber:
                                widget.provider.botWhatsAppNumber,
                            onLogStamp: () => _showQuickCheckInDialog(
                              context,
                              activeVenue,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.qr_code_2_rounded),
                        label: const Text('Counter QR'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _showQuickCheckInDialog(context, activeVenue),
                        icon: const Icon(Icons.add_task_rounded),
                        label: const Text('+1 Stamp'),
                      ),
                    ),
                  ],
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
                  'Redeem Customer Code',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
                const SizedBox(height: 2),
                const Text(
                  '1-time use · Stamp rewards valid 3 months, Win-back offers 7 days',
                  style: TextStyle(fontSize: 11, color: Colors.white54),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _redeemCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          hintText: 'RWD-XXXX or WB-XXXX',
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
        const SizedBox(height: 12),
        Row(
          children: [
            _StatTile(label: 'Regulars', value: '${stats.totalCustomers}'),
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
        ),
        if (!locked) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF22F3A8).withOpacity(0.09),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFF22F3A8).withOpacity(0.28),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.trending_up_rounded,
                  color: Color(0xFF22F3A8),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '14-Day Pilot · ₹${stats.estimatedRecoveredInr} recovered vs ₹999/mo plan',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF22F3A8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (stats.inactiveCount > 0) ...[
          const SizedBox(height: 10),
          InkWell(
            onTap: widget.onOpenCustomers,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.amber.withOpacity(0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: Colors.amber, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${stats.inactiveCount} regular${stats.inactiveCount == 1 ? '' : 's'} inactive ${activeVenue.winBackDays}+ days (~₹${stats.atRiskInr} at risk)',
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
        ],
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Simple Rules',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  '• Check-in: Customer scans Counter QR → sends WhatsApp (or tap +1 Stamp).\n'
                  '• Stamp Reward (RWD-XXXX): 1-time use, valid 3 months from 1st scan.\n'
                  '• Win-Back / Blast (WB-XXXX / SH-XXXX): 1-time use, valid 7 days.\n'
                  '• Extra stamps: ${activeVenue.rolloverExtraStamps ? 'Roll over to next reward' : 'Cap at ${activeVenue.stampsRequired} until redeemed'}.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white70,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showQuickCheckInDialog(
    BuildContext context,
    BusinessVenue venue,
  ) async {
    final phoneCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Customer Check-In'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Enter the customer phone from their WhatsApp message (or walk-in) to add +1 stamp.',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Customer Phone *',
                hintText: '9876543210',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Customer Name (optional)',
                hintText: 'e.g. Aarav',
              ),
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
              final res = await widget.provider.checkIn(
                venueCode: venue.code,
                customerPhone: phoneCtrl.text,
                customerName: nameCtrl.text,
              );
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              if (!context.mounted) return;
              final card = res.card;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  duration: const Duration(seconds: 6),
                  content: Text(res.message),
                  action: (res.ok && card != null)
                      ? SnackBarAction(
                          label: 'Send WhatsApp',
                          onPressed: () =>
                              _sendStampWhatsAppReply(context, venue, card),
                        )
                      : null,
                ),
              );
            },
            child: const Text('Add Stamp'),
          ),
        ],
      ),
    );
    phoneCtrl.dispose();
    nameCtrl.dispose();
  }

  Future<void> _sendStampWhatsAppReply(
    BuildContext context,
    BusinessVenue venue,
    CustomerLoyaltyCard card,
  ) async {
    final digits = card.customerPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final phone = digits.length == 10 ? '91$digits' : digits;
    final msg = LoyaltyEngineService.buildStampConfirmationMessage(venue, card);
    final uri = Uri.https('wa.me', '/$phone', {'text': msg});
    var launched = false;
    try {
      launched = await const MethodChannel('com.liferoi.app/launcher')
              .invokeMethod<bool>('openUrl', {'url': uri.toString()}) ??
          false;
    } catch (_) {}
    if (!launched && context.mounted) {
      await Clipboard.setData(ClipboardData(text: msg));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Copied stamp message to clipboard')),
        );
      }
    }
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
    var rolloverExtraStamps = true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Set Up Shop'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Shop Name'),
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
                      const InputDecoration(labelText: 'Avg Bill (₹)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: waCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp Number',
                    hintText: 'e.g. 9876543210',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: reviewCtrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Google Review Link (optional)',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: stamps,
                  decoration:
                      const InputDecoration(labelText: 'Stamps Needed'),
                  items: const [3, 4, 5, 7, 10]
                      .map((s) =>
                          DropdownMenuItem(value: s, child: Text('$s stamps')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => stamps = v);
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
                      child: Text('Rollover extra stamps'),
                    ),
                    DropdownMenuItem(
                      value: false,
                      child: Text('Cap until redeemed'),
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
                  winBackDays: selectedTemplate.winBackDays,
                  winBackOffer: selectedTemplate.winBackOffer,
                  merchantWhatsApp: waCtrl.text,
                  googleReviewUrl: reviewCtrl.text,
                  rolloverExtraStamps: rolloverExtraStamps,
                );
                widget.onSelectVenue(created.id);
              },
              child: const Text('Save'),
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
        title: const Text('Join Shop as Staff'),
        content: TextField(
          controller: codeCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Shop Code (VEN-XXXXXX)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final res = await widget.provider.joinVenueByCode(codeCtrl.text);
              if (res.venue != null) widget.onSelectVenue(res.venue!.id);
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

class _CustomersTab extends StatelessWidget {
  final LoyaltyProvider provider;
  final String? selectedVenueId;

  const _CustomersTab({
    required this.provider,
    required this.selectedVenueId,
  });

  static const MethodChannel _launcherChannel =
      MethodChannel('com.liferoi.app/launcher');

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
        'Hi ${card.customerName}! We miss you at ${venue.name}. Here is a perk for your next visit: $offerText';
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
          const SnackBar(content: Text('Copied message to clipboard')),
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
          const SnackBar(content: Text('Copied SMS to clipboard')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final venues = provider.venues;
    final venue = venues.isEmpty
        ? null
        : (venues.where((v) => v.id == selectedVenueId).firstOrNull ??
            venues.first);

    if (venue == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Set up your shop in Counter first.',
            style: TextStyle(color: Colors.white60),
          ),
        ),
      );
    }

    final venueCards =
        provider.cards.where((c) => c.venueId == venue.id).toList();
    final now = DateTime.now();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Regulars (${venueCards.length})',
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _showAddGuestDialog(context, venue),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
              label: const Text('Add Guest'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (venueCards.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No customers yet. Customers appear here when they scan your Counter QR or when you add a guest.',
                style: TextStyle(fontSize: 13, color: Colors.white60),
              ),
            ),
          )
        else
          for (final c in venueCards) ...[
            Builder(
              builder: (context) {
                final daysAgo = now.difference(c.lastVisitAt).inDays;
                final isInactive = daysAgo >= venue.winBackDays;
                final stepsLeft = (venue.stampsRequired - c.stampsCount)
                    .clamp(0, venue.stampsRequired);
                final stepText =
                    '$stepsLeft ${stepsLeft == 1 ? 'step' : 'steps'} away';
                final visitedText = daysAgo == 0 ? 'today' : '${daysAgo}d ago';
                final statusText = c.hasActiveOffer
                    ? 'Offer ready (${c.activeRedeemCode}) · $visitedText'
                    : '${c.stampsCount}/${venue.stampsRequired} · $stepText · $visitedText';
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
                      c.customerName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      statusText,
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
                            final res = await provider.checkIn(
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
                          tooltip: 'WhatsApp',
                          icon: const Icon(
                            Icons.chat_rounded,
                            color: Color(0xFF22F3A8),
                            size: 20,
                          ),
                          onPressed: () =>
                              _sendViaWhatsApp(context, venue, c),
                        ),
                        IconButton(
                          tooltip: 'SMS',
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
      ],
    );
  }

  Future<void> _showAddGuestDialog(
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
              decoration: const InputDecoration(labelText: 'Phone Number'),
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
              final res = await provider.checkIn(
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

class _SettingsScreen extends StatelessWidget {
  final LoyaltyProvider provider;

  const _SettingsScreen({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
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
                        ? 'Not set · Tap to connect Cloud API bot'
                        : '+${provider.botWhatsAppNumber}',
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
                        ? 'Enabled · Protects Revenue & Settings'
                        : 'Off · Tap to set a 4-digit PIN',
                  ),
                  onTap: () => _showSetPinDialog(context, provider),
                ),
                const Divider(height: 1, color: Colors.white10),
                ListTile(
                  leading: const Icon(Icons.sync_rounded),
                  title: const Text('Sync with Cloud'),
                  onTap: () async {
                    await provider.syncCloudCounters();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Synced with Cloud')),
                      );
                    }
                  },
                ),
                const Divider(height: 1, color: Colors.white10),
                ListTile(
                  leading: const Icon(Icons.auto_awesome_rounded),
                  title: const Text('Load Demo Café'),
                  onTap: () async {
                    await provider.loadDemoData();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Demo café loaded')),
                      );
                    }
                  },
                ),
                const Divider(height: 1, color: Colors.white10),
                ListTile(
                  leading: const Icon(
                    Icons.admin_panel_settings_outlined,
                    color: Color(0xFF10B981),
                  ),
                  title: const Text('Platform Admin'),
                  subtitle: const Text(
                    'All merchants & customer visit timelines',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AdminConsoleScreen(),
                    ),
                  ),
                ),
                const Divider(height: 1, color: Colors.white10),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                  ),
                  title: const Text('Clear Local Data'),
                  onTap: () => _confirmAndClearData(context, provider),
                ),
              ],
            ),
          ),
        ],
      ),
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
          decoration: const InputDecoration(hintText: 'e.g. 919876543210'),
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
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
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
            labelText: '4-digit PIN (blank to disable)',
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
          children: [
            const Text('Removes all local shops, stamp cards, and campaigns.'),
            if (provider.hasOwnerPin) ...[
              const SizedBox(height: 12),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration:
                    const InputDecoration(labelText: 'Enter 4-digit Owner PIN'),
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
  final VoidCallback? onLogStamp;

  const _CounterQrDialog({
    required this.venue,
    this.botWhatsAppNumber = '',
    this.onLogStamp,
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
            Text(
              widget.botWhatsAppNumber.trim().isNotEmpty
                  ? 'Bot auto-sync active — stamps appear automatically after customer sends.'
                  : 'Personal WhatsApp mode — after seeing their message, tap +1 Stamp.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.onLogStamp != null)
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              widget.onLogStamp!();
            },
            child: const Text('+1 Stamp'),
          ),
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
