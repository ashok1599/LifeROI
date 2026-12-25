import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/loyalty_models.dart';
import '../services/firestore_sync_service.dart';
import '../services/loyalty_engine_service.dart';

typedef AdminAuthCallback = Future<bool> Function(String email, String password);

class AdminConsoleScreen extends StatefulWidget {
  static const String allowedAdminEmail = 'ashokkumar1599@gmail.com';

  /// Optional auth override for unit/widget tests.
  final AdminAuthCallback? onAuthenticate;

  const AdminConsoleScreen({super.key, this.onAuthenticate});

  @override
  State<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends State<AdminConsoleScreen> {
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();

  bool _unlocked = false;
  bool _signingIn = false;
  bool _obscurePassword = true;
  String? _authError;
  bool _loading = false;
  List<BusinessVenue> _venues = const [];
  List<CustomerLoyaltyCard> _cards = const [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _checkExistingSession();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkExistingSession() async {
    if (widget.onAuthenticate != null) return;
    try {
      await FirestoreSyncService.instance.initialize();
      final user = FirebaseAuth.instance.currentUser;
      if (user != null &&
          (user.email ?? '').trim().toLowerCase() ==
              AdminConsoleScreen.allowedAdminEmail) {
        if (!mounted) return;
        setState(() => _unlocked = true);
        await _loadData();
      }
    } catch (_) {}
  }

  Future<void> _attemptSignIn() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _authError = 'Enter your admin email and password.');
      return;
    }
    if (email != AdminConsoleScreen.allowedAdminEmail) {
      setState(() => _authError = 'Access restricted to Platform Admin only.');
      return;
    }

    setState(() {
      _signingIn = true;
      _authError = null;
    });

    try {
      bool ok = false;
      if (widget.onAuthenticate != null) {
        ok = await widget.onAuthenticate!(email, password);
      } else {
        final initialized = await FirestoreSyncService.instance.initialize();
        if (!initialized) {
          setState(
            () => _authError = 'Firebase is not configured or offline.',
          );
          return;
        }
        final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        final signedEmail = (cred.user?.email ?? '').trim().toLowerCase();
        if (signedEmail == AdminConsoleScreen.allowedAdminEmail) {
          ok = true;
        } else {
          await FirebaseAuth.instance.signOut();
          ok = false;
        }
      }

      if (!mounted) return;
      if (!ok) {
        setState(() => _authError = 'Invalid admin credentials.');
        return;
      }

      _passwordCtrl.clear();
      setState(() {
        _unlocked = true;
        _authError = null;
      });
      await _loadData();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _authError = e.message ?? 'Sign-in failed.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _authError = 'Could not verify admin credentials.');
    } finally {
      if (mounted) {
        setState(() => _signingIn = false);
      }
    }
  }

  Future<void> _signOutAndLock() async {
    if (widget.onAuthenticate == null) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
    }
    _passwordCtrl.clear();
    if (!mounted) return;
    setState(() {
      _unlocked = false;
      _authError = null;
    });
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final res = await LoyaltyEngineService.instance.fetchAllForAdmin();
      if (!mounted) return;
      setState(() {
        _venues = res.venues;
        _cards = res.cards;
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  List<_CustomerProfileSummary> _buildCustomerProfiles() {
    final Map<String, List<CustomerLoyaltyCard>> byPhone = {};
    for (final c in _cards) {
      final key = c.customerPhone.trim().isNotEmpty
          ? c.customerPhone.trim()
          : c.id;
      byPhone.putIfAbsent(key, () => []).add(c);
    }

    final query = _searchQuery.trim().toLowerCase();
    final List<_CustomerProfileSummary> profiles = [];
    for (final entry in byPhone.entries) {
      final cards = entry.value;
      String name = '';
      DateTime latest = cards.first.lastVisitAt;
      int totalVisits = 0;
      int totalRedeemed = 0;
      final List<_VisitTimelineItem> timeline = [];

      for (final card in cards) {
        if (name.isEmpty && card.customerName.trim().isNotEmpty) {
          name = card.customerName.trim();
        }
        if (card.lastVisitAt.isAfter(latest)) {
          latest = card.lastVisitAt;
        }
        totalVisits += card.totalVisits;
        totalRedeemed += card.redeemedCount;
        final stamps = card.visitHistory.isNotEmpty
            ? card.visitHistory
            : [card.lastVisitAt];
        for (final ts in stamps) {
          timeline.add(
            _VisitTimelineItem(
              timestamp: ts,
              venueName: card.venueName,
              venueCode: card.venueCode,
              stampsCount: card.stampsCount,
            ),
          );
        }
      }

      timeline.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      final displayName = name.isNotEmpty ? name : entry.key;
      if (query.isNotEmpty &&
          !displayName.toLowerCase().contains(query) &&
          !entry.key.toLowerCase().contains(query)) {
        continue;
      }

      profiles.add(
        _CustomerProfileSummary(
          phone: entry.key,
          name: displayName,
          venuesCount: cards.map((c) => c.venueId).toSet().length,
          totalVisits: totalVisits,
          totalRedeemed: totalRedeemed,
          lastVisitAt: latest,
          timeline: timeline,
          cards: cards,
        ),
      );
    }

    profiles.sort((a, b) => b.lastVisitAt.compareTo(a.lastVisitAt));
    return profiles;
  }

  void _openCustomerTimeline(_CustomerProfileSummary profile) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141821),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CustomerTimelineSheet(profile: profile),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_unlocked) {
      return Scaffold(
        appBar: AppBar(title: const Text('Platform Admin Login')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.admin_panel_settings_rounded,
                        size: 40,
                        color: Color(0xFF10B981),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Platform Admin Only',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Restricted to the TimeLine platform owner account.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white60, fontSize: 13),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Admin Email',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        onSubmitted: (_) => _attemptSignIn(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          errorText: _authError,
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _signingIn ? null : _attemptSignIn,
                        icon: _signingIn
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.login_rounded),
                        label: Text(
                          _signingIn ? 'Signing in...' : 'Sign In as Admin',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final profiles = _buildCustomerProfiles();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('TimeLine · Platform Admin'),
          actions: [
            IconButton(
              tooltip: 'Sign Out & Lock',
              icon: const Icon(Icons.logout_rounded),
              onPressed: _signOutAndLock,
            ),
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loadData,
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: 'Merchants (${_venues.length})'),
              Tab(text: 'Customers (${profiles.length})'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _MerchantsTab(venues: _venues, cards: _cards),
                  _CustomerProfilesTab(
                    profiles: profiles,
                    searchCtrl: _searchCtrl,
                    onSearchChanged: (v) => setState(() => _searchQuery = v),
                    onTapProfile: _openCustomerTimeline,
                  ),
                ],
              ),
      ),
    );
  }
}

class _MerchantsTab extends StatelessWidget {
  final List<BusinessVenue> venues;
  final List<CustomerLoyaltyCard> cards;

  const _MerchantsTab({required this.venues, required this.cards});

  @override
  Widget build(BuildContext context) {
    if (venues.isEmpty) {
      return const Center(
        child: Text(
          'No merchants registered yet.',
          style: TextStyle(color: Colors.white60),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: venues.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final venue = venues[index];
        final stats = LoyaltyEngineService.instance.computeMerchantStats(
          venue,
          cards,
        );
        final venueCards = cards.where((c) => c.venueId == venue.id).length;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        venue.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        venue.code,
                        style: const TextStyle(
                          color: Color(0xFF10B981),
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${venue.category} · ${venue.stampsRequired} stamps → ${venue.rewardTitle}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _StatPill(label: 'Customers', value: '$venueCards'),
                    _StatPill(
                      label: 'Regulars',
                      value: '${stats.repeatCustomers}',
                    ),
                    _StatPill(
                      label: 'Repeat',
                      value: '${stats.repeatRatePercent.toStringAsFixed(0)}%',
                    ),
                    _StatPill(
                      label: 'Redeemed',
                      value: '${stats.totalRedemptions}',
                    ),
                    _StatPill(
                      label: 'Recovered',
                      value: '₹${stats.estimatedRecoveredInr}',
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;

  const _StatPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _CustomerProfilesTab extends StatelessWidget {
  final List<_CustomerProfileSummary> profiles;
  final TextEditingController searchCtrl;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<_CustomerProfileSummary> onTapProfile;

  const _CustomerProfilesTab({
    required this.profiles,
    required this.searchCtrl,
    required this.onSearchChanged,
    required this.onTapProfile,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: searchCtrl,
            onChanged: onSearchChanged,
            decoration: const InputDecoration(
              hintText: 'Search by customer name or phone',
              prefixIcon: Icon(Icons.search_rounded),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: profiles.isEmpty
              ? const Center(
                  child: Text(
                    'No matching customer profiles.',
                    style: TextStyle(color: Colors.white60),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: profiles.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final p = profiles[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              const Color(0xFF10B981).withOpacity(0.2),
                          child: Text(
                            p.name.substring(0, 1).toUpperCase(),
                            style: const TextStyle(
                              color: Color(0xFF10B981),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(
                          p.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${p.phone} · ${p.venuesCount} venues · ${p.totalVisits} visits',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                        trailing: const Icon(Icons.timeline_rounded),
                        onTap: () => onTapProfile(p),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

enum _TimelineRange { days7, days30, all }

class _CustomerTimelineSheet extends StatefulWidget {
  final _CustomerProfileSummary profile;

  const _CustomerTimelineSheet({required this.profile});

  @override
  State<_CustomerTimelineSheet> createState() => _CustomerTimelineSheetState();
}

class _CustomerTimelineSheetState extends State<_CustomerTimelineSheet> {
  _TimelineRange _range = _TimelineRange.days30;

  List<_VisitTimelineItem> get _filteredTimeline {
    if (_range == _TimelineRange.all) return widget.profile.timeline;
    final cutoff = DateTime.now().subtract(
      Duration(days: _range == _TimelineRange.days7 ? 7 : 30),
    );
    return widget.profile.timeline
        .where((item) => !item.timestamp.isBefore(cutoff))
        .toList();
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final m = months[local.month - 1];
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.day} $m ${local.year} · $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final items = _filteredTimeline;
    final uniqueVenues = items.map((e) => e.venueName).toSet().length;

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollCtrl) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.profile.name,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 2),
            Text(
              '${widget.profile.phone} · ${items.length} visits across $uniqueVenues venues',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 14),
            SegmentedButton<_TimelineRange>(
              segments: const [
                ButtonSegment(
                  value: _TimelineRange.days7,
                  label: Text('7 Days'),
                ),
                ButtonSegment(
                  value: _TimelineRange.days30,
                  label: Text('30 Days'),
                ),
                ButtonSegment(
                  value: _TimelineRange.all,
                  label: Text('All Time'),
                ),
              ],
              selected: {_range},
              onSelectionChanged: (sel) => setState(() => _range = sel.first),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: items.isEmpty
                  ? const Center(
                      child: Text(
                        'No visits recorded in this timeframe.',
                        style: TextStyle(color: Colors.white60),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollCtrl,
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final isLast = index == items.length - 1;
                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                width: 24,
                                child: Column(
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      margin: const EdgeInsets.only(top: 5),
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF10B981),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    if (!isLast)
                                      Expanded(
                                        child: Container(
                                          width: 2,
                                          color: Colors.white12,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.venueName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${_formatDateTime(item.timestamp)} · Code ${item.venueCode}',
                                        style: const TextStyle(
                                          color: Colors.white60,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomerProfileSummary {
  final String phone;
  final String name;
  final int venuesCount;
  final int totalVisits;
  final int totalRedeemed;
  final DateTime lastVisitAt;
  final List<_VisitTimelineItem> timeline;
  final List<CustomerLoyaltyCard> cards;

  const _CustomerProfileSummary({
    required this.phone,
    required this.name,
    required this.venuesCount,
    required this.totalVisits,
    required this.totalRedeemed,
    required this.lastVisitAt,
    required this.timeline,
    required this.cards,
  });
}

class _VisitTimelineItem {
  final DateTime timestamp;
  final String venueName;
  final String venueCode;
  final int stampsCount;

  const _VisitTimelineItem({
    required this.timestamp,
    required this.venueName,
    required this.venueCode,
    required this.stampsCount,
  });
}
