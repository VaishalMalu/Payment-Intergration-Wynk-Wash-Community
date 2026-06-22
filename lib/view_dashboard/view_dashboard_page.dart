import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/supabase_config.dart';
import '../core/models/worker_access.dart';
import '../core/services/realtime_service.dart';
import '../core/theme/theme.dart';
import 'flat_detail_page.dart';
import 'secretary_profile_page.dart';
import 'widgets/worker_list_tile.dart';

class ViewDashboardPage extends StatefulWidget {
  final Map<String, dynamic> loginData;
  const ViewDashboardPage({super.key, required this.loginData});

  @override
  State<ViewDashboardPage> createState() => _ViewDashboardPageState();
}

class _ViewDashboardPageState extends State<ViewDashboardPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _searchCtrl = TextEditingController();

  // Residents
  List<Map<String, dynamic>> _allUsers = [];
  List<Map<String, dynamic>> _filtered = [];
  // Subscriptions keyed by user_id
  Map<String, Map<String, dynamic>> _subByUser = {};
  // Today's wash status keyed by user_id
  Map<String, String> _washStatusByUser = {};

  // Today's team (coordinator + workers from today's zone)
  List<Map<String, dynamic>> _todayTeam = [];

  // Worker history (all apartment_workers ever assigned)
  List<ApartmentWorker> _workerHistory = [];

  bool _loading = true;
  String? _apartmentId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _apartmentId = widget.loginData['apartment_id'] as String?;
    _load();
    _searchCtrl.addListener(_filter);
  }

  @override
  void dispose() {
    RealtimeService().unsubscribe();
    _searchCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_apartmentId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    await Future.wait([
      _loadUsers(),
      _loadTodayTeam(),
      _loadWorkerHistory(),
    ]).timeout(const Duration(seconds: 12), onTimeout: () => []);
    _setupRealtime();
    if (mounted) setState(() => _loading = false);
  }

  // ── Residents ──────────────────────────────────────────────────────────────

  Future<void> _loadUsers() async {
    try {
      final res = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/users'
            '?apartment_id=eq.$_apartmentId'
            '&select=id,name,phone,flat_number,apartment_id'),
        headers: _anonHeaders,
      );
      if (res.statusCode != 200) return;
      final list = (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
      if (list.isEmpty) return;

      // Fetch subscriptions for all these users
      final userIds = list.map((u) => u['id'] as String).toList();
      final inClause = userIds.map((id) => '"$id"').join(',');
      final subRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/community_subscriptions'
            '?user_id=in.($inClause)'
            '&select=id,user_id,status,plan_type,total_washes,washes_used,end_date'
            '&order=created_at.desc'),
        headers: _anonHeaders,
      );

      final subMap = <String, Map<String, dynamic>>{};
      if (subRes.statusCode == 200) {
        for (final s in jsonDecode(subRes.body) as List) {
          final m = s as Map<String, dynamic>;
          final uid = m['user_id'] as String;
          if (!subMap.containsKey(uid)) subMap[uid] = m;
        }
      }

      // Fetch today's wash status from subscription_wash_days
      final today = DateTime.now().toIso8601String().split('T').first;
      final subIds = subMap.values.map((s) => '"${s['id']}"').join(',');
      final washMap = <String, String>{};
      if (subIds.isNotEmpty) {
        final wdRes = await http.get(
          Uri.parse(
              '${SupabaseConfig.url}/rest/v1/subscription_wash_days'
              '?subscription_id=in.($subIds)'
              '&wash_date=eq.$today'
              '&select=subscription_id,status'),
          headers: _anonHeaders,
        );
        if (wdRes.statusCode == 200) {
          for (final w in jsonDecode(wdRes.body) as List) {
            final m = w as Map<String, dynamic>;
            final subId = m['subscription_id'] as String;
            // Find user for this sub
            final uid = subMap.entries
                .firstWhere((e) => e.value['id'] == subId,
                    orElse: () => MapEntry('', {}))
                .key;
            if (uid.isNotEmpty) washMap[uid] = m['status'] as String? ?? '';
          }
        }
      }

      if (mounted) {
        setState(() {
          _allUsers = list;
          _filtered = list;
          _subByUser = subMap;
          _washStatusByUser = washMap;
        });
      }
    } catch (_) {}
  }

  // ── Today's team ───────────────────────────────────────────────────────────

  Future<void> _loadTodayTeam() async {
    try {
      final today = DateTime.now().toIso8601String().split('T').first;

      // Resolve apartment_id: _apartmentId may point to apartment_secretaries.id
      // Resolve to canonical apartments.id via bridge table
      String aptId = _apartmentId!;
      final bridgeRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartment_secretaries'
            '?id=eq.$_apartmentId&select=migrated_apartment_id'),
        headers: _anonHeaders,
      );
      if (bridgeRes.statusCode == 200) {
        final bridgeList = jsonDecode(bridgeRes.body) as List;
        if (bridgeList.isNotEmpty) {
          final migratedId = bridgeList.first['migrated_apartment_id'] as String?;
          if (migratedId != null) aptId = migratedId;
        }
      }

      // Find only TODAY's zone — not future sessions
      final zoneRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartment_zones'
            '?apartment_id=eq.$aptId'
            '&session_date=eq.$today'
            '&coordinator_user_id=not.is.null'
            '&select=id,status,coordinator_user_id,block_name,session_date'
            '&order=session_date.asc&limit=1'),
        headers: _anonHeaders,
      );
      if (zoneRes.statusCode != 200) return;
      final zones = jsonDecode(zoneRes.body) as List;
      if (zones.isEmpty) return;

      final zone = zones.first as Map<String, dynamic>;
      final zoneId = zone['id'] as String;
      final coordId = zone['coordinator_user_id'] as String?;
      final zoneStatus = zone['status'] as String? ?? 'PENDING';
      final sessionDate = zone['session_date'] as String? ?? today;
      final isToday = sessionDate == today;

      final team = <Map<String, dynamic>>[];

      // Fetch coordinator details
      if (coordId != null) {
        final coordRes = await http.get(
          Uri.parse(
              '${SupabaseConfig.url}/rest/v1/users'
              '?id=eq.$coordId'
              '&select=id,name,phone,is_suspended'),
          headers: _anonHeaders,
        );
        if (coordRes.statusCode == 200) {
          final list = jsonDecode(coordRes.body) as List;
          if (list.isNotEmpty) {
            final c = Map<String, dynamic>.from(list.first as Map);
            c['role_label'] = 'Coordinator';
            c['zone_status'] = zoneStatus;
            c['session_date'] = sessionDate;
            c['is_today'] = isToday;
            team.add(c);
            _checkSuspended(c);
          }
        }
      }

      // Fetch workers in this zone
      final workerRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartment_zone_workers'
            '?zone_id=eq.$zoneId'
            '&select=worker_user_id'),
        headers: _anonHeaders,
      );
      if (workerRes.statusCode == 200) {
        final workers = jsonDecode(workerRes.body) as List;
        for (final w in workers) {
          final wId = (w as Map)['worker_user_id'] as String?;
          if (wId == null || wId == coordId) continue;
          final wRes = await http.get(
            Uri.parse(
                '${SupabaseConfig.url}/rest/v1/users'
                '?id=eq.$wId'
                '&select=id,name,phone,is_suspended'),
            headers: _anonHeaders,
          );
          if (wRes.statusCode == 200) {
            final list = jsonDecode(wRes.body) as List;
            if (list.isNotEmpty) {
              final wm = Map<String, dynamic>.from(list.first as Map);
              wm['role_label'] = 'Worker';
              wm['zone_status'] = zoneStatus;
              wm['session_date'] = sessionDate;
              wm['is_today'] = isToday;
              team.add(wm);
              _checkSuspended(wm);
            }
          }
        }
      }

      if (mounted) setState(() => _todayTeam = team);
    } catch (_) {}
  }

  void _checkSuspended(Map<String, dynamic> person) {
    final suspended = person['is_suspended'] as bool? ?? false;
    if (suspended && mounted) {
      final name = person['name'] as String? ?? 'A worker';
      final role = person['role_label'] as String? ?? 'Worker';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(children: [
              const Icon(Icons.warning_amber, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(
                '$role $name has been suspended from WynkWash',
                style: const TextStyle(fontWeight: FontWeight.w600),
              )),
            ]),
            backgroundColor: Colors.red.shade700,
            duration: const Duration(seconds: 6),
          ),
        );
      });
    }
  }

  // ── Worker history ─────────────────────────────────────────────────────────

  Future<void> _loadWorkerHistory() async {
    try {
      final res = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartment_workers'
            '?apartment_id=eq.$_apartmentId'
            '&select=*,users!worker_id(profile_photo_url)'
            '&order=added_at.desc'),
        headers: _anonHeaders,
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        if (mounted) {
          setState(() => _workerHistory = list.map((e) {
            final m = Map<String, dynamic>.from(e as Map);
            // Flatten profile_photo_url from joined users row
            final userJoin = m['users'] as Map?;
            if (userJoin != null) {
              m['profile_photo_url'] = userJoin['profile_photo_url'];
            }
            return ApartmentWorker.fromJson(m);
          }).toList());
        }
      }
    } catch (_) {}
  }

  void _setupRealtime() {
    if (_apartmentId == null) return;
    RealtimeService().subscribeToWorkerUpdates(_apartmentId!, (event, payload) {
      if (mounted) {
        _loadTodayTeam().then((_) => setState(() {}));
        _loadWorkerHistory().then((_) => setState(() {}));
      }
    });
  }

  void _filter() {
    final q = _searchCtrl.text.trim().toLowerCase();
    setState(() {
      _filtered = q.isEmpty
          ? _allUsers
          : _allUsers.where((u) {
              final name = (u['name'] as String? ?? '').toLowerCase();
              final flat = (u['flat_number'] as String? ?? '').toLowerCase();
              final phone = (u['phone'] as String? ?? '').toLowerCase();
              return name.contains(q) || flat.contains(q) || phone.contains(q);
            }).toList();
    });
  }

  Map<String, String> get _anonHeaders => {
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
      };

  @override
  Widget build(BuildContext context) {
    final aptName =
        widget.loginData['apartment_name'] as String? ?? 'Apartment';
    final todayCount = _todayTeam.length;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(aptName,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 16)),
            const Text('Secretary View',
                style: TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_outline),
            tooltip: 'Profile',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    SecretaryProfilePage(loginData: widget.loginData),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.remove('view_login_data');
              if (context.mounted) {
                Navigator.of(context)
                    .pushNamedAndRemoveUntil('/login', (_) => false);
              }
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.accent,
          unselectedLabelColor: Colors.grey,
          indicatorColor: AppTheme.accent,
          tabs: [
            Tab(text: 'Residents (${_filtered.length})'),
            Tab(text: "Today's Team ($todayCount)"),
            Tab(text: 'Worker History'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Search by flat, name, phone...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                _filter();
                              })
                          : null,
                      contentPadding:
                          const EdgeInsets.symmetric(vertical: 10),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              BorderSide(color: Colors.grey.shade200)),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              BorderSide(color: Colors.grey.shade200)),
                    ),
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _ResidentsTab(
                        users: _filtered,
                        subByUser: _subByUser,
                        washStatusByUser: _washStatusByUser,
                      ),
                      _TodayTeamTab(team: _todayTeam),
                      _WorkerHistoryTab(workers: _workerHistory),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// ── Residents tab ─────────────────────────────────────────────────────────────

class _ResidentsTab extends StatelessWidget {
  final List<Map<String, dynamic>> users;
  final Map<String, Map<String, dynamic>> subByUser;
  final Map<String, String> washStatusByUser;

  const _ResidentsTab({
    required this.users,
    required this.subByUser,
    required this.washStatusByUser,
  });

  @override
  Widget build(BuildContext context) {
    if (users.isEmpty) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.people_outline, size: 48, color: Colors.grey),
          SizedBox(height: 12),
          Text('No residents found', style: TextStyle(color: Colors.grey)),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: () async {},
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: users.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final u = users[i];
          final uid = u['id'] as String;
          final sub = subByUser[uid];
          final washStatus = washStatusByUser[uid];
          return GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => FlatDetailPage(user: u)),
            ),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    CircleAvatar(
                      backgroundColor: AppTheme.accent.withAlpha(30),
                      child: Text(
                        (u['name'] as String? ?? '?')
                            .substring(0, 1)
                            .toUpperCase(),
                        style: const TextStyle(
                            color: AppTheme.accent,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(u['name'] as String? ?? '-',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primary)),
                            Text(
                              'Flat ${u['flat_number'] ?? '-'}  ·  ${u['phone'] ?? '-'}',
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 12),
                            ),
                          ]),
                    ),
                    const Icon(Icons.chevron_right,
                        color: Colors.grey, size: 20),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    // Subscription status
                    _SubBadge(sub: sub),
                    const SizedBox(width: 8),
                    // Today's wash status
                    if (washStatus != null && washStatus.isNotEmpty)
                      _WashBadge(status: washStatus),
                  ]),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SubBadge extends StatelessWidget {
  final Map<String, dynamic>? sub;
  const _SubBadge({required this.sub});

  @override
  Widget build(BuildContext context) {
    if (sub == null) {
      return _badge('No subscription', Colors.grey);
    }
    final status = sub!['status'] as String? ?? '';
    final plan = sub!['plan_type'] as String? ?? '';
    final used = sub!['washes_used'] as int? ?? 0;
    final total = sub!['total_washes'] as int? ?? 0;
    final label = status == 'active'
        ? '${plan == 'ultra_pro' ? 'Ultra Pro' : plan == 'pro' ? 'Pro' : 'Ultra'} · $used/$total washes'
        : status == 'expired'
            ? 'Expired'
            : 'No subscription';
    final color = status == 'active'
        ? Colors.green
        : status == 'expired'
            ? Colors.red
            : Colors.grey;
    return _badge(label, color);
  }

  Widget _badge(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withAlpha(60)),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: color.withAlpha(200))),
      );
}

class _WashBadge extends StatelessWidget {
  final String status;
  const _WashBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final map = {
      'scheduled': ('Today: Scheduled', Colors.blue),
      'completed': ('Today: Done ✓', Colors.green),
      'skipped': ('Today: Skipped', Colors.orange),
    };
    final (label, color) =
        map[status] ?? ('Today: $status', Colors.grey);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color.withAlpha(200))),
    );
  }
}

// ── Today's team tab ──────────────────────────────────────────────────────────

class _TodayTeamTab extends StatelessWidget {
  final List<Map<String, dynamic>> team;
  const _TodayTeamTab({required this.team});

  @override
  Widget build(BuildContext context) {
    if (team.isEmpty) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.engineering_outlined, size: 48, color: Colors.grey),
          SizedBox(height: 12),
          Text("No session scheduled for today",
              style: TextStyle(color: Colors.grey, fontSize: 14)),
          SizedBox(height: 4),
          Text("Check back later or contact your coordinator",
              style: TextStyle(color: Colors.grey, fontSize: 12)),
        ]),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: team.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) => GestureDetector(
        onTap: () => _showWorkerAccessSheet(context, team[i]),
        child: _TeamMemberTile(person: team[i]),
      ),
    );
  }
}

void _showWorkerAccessSheet(BuildContext context, Map<String, dynamic> person) {
  final name = person['name'] as String? ?? '—';
  final phone = person['phone'] as String? ?? '';
  final role = person['role_label'] as String? ?? 'Worker';
  final suspended = person['is_suspended'] as bool? ?? false;
  final zoneStatus = person['zone_status'] as String? ?? 'PENDING';
  final isCoord = role == 'Coordinator';

  // Today-only: access is granted unless suspended or session cancelled
  final bool hasAccess = !suspended && zoneStatus != 'CANCELLED';

  final Color accessColor = hasAccess ? Colors.green : Colors.red;
  final IconData accessIcon = hasAccess ? Icons.check_circle : Icons.cancel;
  final String accessTitle = hasAccess ? 'Allowed Today' : 'Access Denied';

  String accessReason;
  if (suspended) {
    accessReason = '$name has been suspended from WynkWash.';
  } else if (zoneStatus == 'CANCELLED') {
    accessReason = "Today's session has been cancelled.";
  } else {
    accessReason = '$name is authorized to enter the apartment today.';
  }

  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40, height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          CircleAvatar(
            radius: 30,
            backgroundColor: (isCoord ? Colors.blue : AppTheme.accent).withAlpha(30),
            child: Icon(
              isCoord ? Icons.manage_accounts : Icons.engineering,
              color: isCoord ? Colors.blue : AppTheme.accent,
              size: 28,
            ),
          ),
          const SizedBox(height: 12),
          Text(name,
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.primary)),
          Text(phone, style: const TextStyle(color: Colors.grey, fontSize: 13)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: (isCoord ? Colors.blue : AppTheme.accent).withAlpha(20),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(role,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isCoord ? Colors.blue.shade700 : AppTheme.accent)),
          ),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: accessColor.withAlpha(20),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accessColor.withAlpha(80)),
            ),
            child: Row(children: [
              Icon(accessIcon, color: accessColor, size: 32),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(accessTitle,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: accessColor)),
                  const SizedBox(height: 4),
                  Text(accessReason,
                      style: TextStyle(fontSize: 12, color: accessColor.withAlpha(180))),
                ]),
              ),
            ]),
          ),
          if (zoneStatus.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.info_outline, size: 14, color: Colors.grey),
              const SizedBox(width: 4),
              Text('Session status: $zoneStatus',
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ]),
          ],
        ],
      ),
    ),
  );
}

class _TeamMemberTile extends StatelessWidget {
  final Map<String, dynamic> person;
  const _TeamMemberTile({required this.person});

  @override
  Widget build(BuildContext context) {
    final name = person['name'] as String? ?? '—';
    final phone = person['phone'] as String? ?? '';
    final role = person['role_label'] as String? ?? 'Worker';
    final suspended = person['is_suspended'] as bool? ?? false;
    final zoneStatus = person['zone_status'] as String? ?? 'PENDING';
    final isCoord = role == 'Coordinator';

    // Today-only: allowed unless suspended or session cancelled
    final bool allowed = !suspended && zoneStatus != 'CANCELLED';

    String accessLabel;
    Color accessColor;
    if (suspended) {
      accessLabel = 'DENIED · SUSPENDED';
      accessColor = Colors.red;
    } else if (zoneStatus == 'CANCELLED') {
      accessLabel = 'DENIED · CANCELLED';
      accessColor = Colors.red;
    } else {
      accessLabel = 'ALLOWED TODAY';
      accessColor = Colors.green;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: suspended
              ? Colors.red.shade200
              : allowed
                  ? Colors.green.shade100
                  : Colors.grey.shade200,
        ),
      ),
      child: Row(children: [
        CircleAvatar(
          backgroundColor: suspended
              ? Colors.red.withAlpha(30)
              : isCoord
                  ? Colors.blue.withAlpha(30)
                  : AppTheme.accent.withAlpha(30),
          child: Icon(
            isCoord ? Icons.manage_accounts : Icons.engineering,
            color: suspended
                ? Colors.red
                : isCoord
                    ? Colors.blue
                    : AppTheme.accent,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: AppTheme.primary)),
            Text(phone,
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 6),
            // ── Access badge — always visible ──────────────────────────
            Row(children: [
              Icon(
                allowed ? Icons.check_circle : Icons.cancel,
                size: 12,
                color: accessColor,
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accessColor.withAlpha(20),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: accessColor.withAlpha(60)),
                ),
                child: Text(
                  accessLabel,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: accessColor,
                  ),
                ),
              ),
            ]),
          ]),
        ),
        const SizedBox(width: 8),
        // Role badge on the right
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isCoord
                  ? Colors.blue.withAlpha(20)
                  : AppTheme.accent.withAlpha(20),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(role,
                style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: isCoord ? Colors.blue.shade700 : AppTheme.accent)),
          ),
          const SizedBox(height: 4),
          const Icon(Icons.chevron_right, color: Colors.grey, size: 16),
        ]),
      ]),
    );
  }
}

// ── Worker history tab ────────────────────────────────────────────────────────

class _WorkerHistoryTab extends StatelessWidget {
  final List<ApartmentWorker> workers;
  const _WorkerHistoryTab({required this.workers});

  @override
  Widget build(BuildContext context) {
    if (workers.isEmpty) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.history, size: 48, color: Colors.grey),
          SizedBox(height: 12),
          Text('No worker history', style: TextStyle(color: Colors.grey)),
        ]),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: workers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) => WorkerListTile(worker: workers[i]),
    );
  }
}
