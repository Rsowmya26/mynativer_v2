import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ---------- Design tokens ----------
const Color _bg = Color(0xFFF1F5EF); // soft tint for fills inside cards
const Color _screenBg = Colors.white; // screen background
const Color _ink = Color(0xFF14261C);
const Color _mute = Color(0xFF667A6E);
const Color _line = Color(0xFFE3EAE2);
const Color _lime = Color(0xFFC6F36B);
const Color _ok = Color(0xFF7BE0A0);
const Color _warn = Color(0xFFFFC857);
const Color _low = Color(0xFFFF8A78);

// ---------- Unified state colours (used by every bar, pill, % text) ----------
const Color _sOk = Color(0xFF2E9E5B); // green  -> >= 85%
const Color _sMid = Color(0xFFE9A21F); // amber  -> 50-84.99%
const Color _sBad = Color(0xFFE8833A); // orange -> < 50%

/// Single source of truth for the three-state colour used everywhere:
/// green (>=85%), amber (50-84.99%), orange (<50%).
Color _factorColor(double pct) {
  if (pct >= 85) return _sOk;
  if (pct >= 50) return _sMid;
  return _sBad;
}

// Backwards-compatible alias (popup, remaining text, etc. already call this)
Color _meterColor(double pct) => _factorColor(pct);

class _Nutrient {
  final String name;
  final IconData icon;
  final num value;
  final num target;
  final String unit;
  final bool isLimit; // sugar / sodium: keep below the target

  const _Nutrient(
    this.name,
    this.icon,
    this.value,
    this.target,
    this.unit, {
    this.isLimit = false,
  });

  double get progress => (value / target).toDouble();

  Color get color {
    final pct = progress * 100;
    if (isLimit) {
      // Mirrored logic for "keep under" factors, same three colours.
      if (pct >= 100) return _sBad;
      if (pct >= 85) return _sMid;
      return _sOk;
    }
    return _factorColor(pct);
  }
}

String _fmt(num n) {
  if (n >= 1000) {
    return n.round().toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]},',
    );
  }
  return n.toString();
}

class HealthyShoppingScreen extends StatefulWidget {
  final String userId;
  final String userName;
  const HealthyShoppingScreen({
    super.key,
    required this.userId,
    this.userName = '',
  });

  @override
  State<HealthyShoppingScreen> createState() => _HealthyShoppingScreenState();
}

class _HealthyShoppingScreenState extends State<HealthyShoppingScreen> {
  final ApiService _apiService = ApiService();

  // ---- API state (get_healthy_shopping_dashboard) ----
  bool _loading = true;
  String? _error;
  double _healthScore = 0; // overall.family_score_current_month_pct
  int _daysInMonth = DateTime.now().day;
  int _daysElapsed = DateTime.now().day;

  // Family members (loaded from the API; more can be added locally)
  final List<_FamilyMember> _members = [];
  final Map<String, int> _ageGroupCounts = {}; // family.age_group_counts

  // Top 10 factors shown on the green score card, built from the API data
  List<_Nutrient> get _nutritionFactors {
    const order = [
      'calories',
      'protein',
      'carbs',
      'fat',
      'fiber',
      'iron',
      'calcium',
      'vitC',
      'vitA',
      'b12',
    ];
    final out = <_Nutrient>[];
    for (final k in order) {
      for (final f in _meterFactors) {
        if (f.key == k) {
          out.add(_Nutrient(f.name, f.icon, f.accCurrent, f.need, f.unit));
        }
      }
    }
    return out;
  }

  // need for the selected period (this month is prorated by the API)
  double _need(_MeterFactor f) => f.need;

  // accomplished already includes outside consumption (from the API)
  double _acc(_MeterFactor f) => f.accCurrent;

  double _pct(_MeterFactor f) {
    final n = _need(f);
    return n > 0 ? _acc(f) / n * 100 : 0;
  }

  final ScrollController _pageScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pageScroll.dispose();
    super.dispose();
  }

  String _errMsg(Object e) {
    final msg = e.toString().replaceFirst('Exception: ', '').trim();
    final technical = RegExp(
      r'https?://|SocketException|FormatException|TimeoutException|HandshakeException|XMLHttpRequest|ClientException|Failed host lookup|Connection (refused|reset|closed)|errno|status code',
      caseSensitive: false,
    ).hasMatch(msg);
    if (msg.isEmpty || technical) {
      return 'Something went wrong. Please check your connection and try again.';
    }
    return msg;
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && !_loading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await _apiService.callApi(
        requestTag: 'get_healthy_shopping_dashboard',
        vcon: {'user_id': widget.userId},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message'] ?? 'Could not load the dashboard');
      }
      final data = content['data'] as Map<String, dynamic>? ?? {};
      if (!mounted) return;
      setState(() {
        _applyData(data);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent || _meterFactors.isEmpty) _error = _errMsg(e);
      });
    }
  }

  static double _d(dynamic v) =>
      v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  // API factor name -> keys used by the product table and this screen
  static const Map<String, String> _keyMap = {
    'carbohydrate': 'carbs',
    'vitamin_a': 'vitA',
    'vitamin_b12': 'b12',
    'vitamin_c': 'vitC',
    'vitamin_d': 'vitD',
    'vitamin_e': 'vitE',
  };

  static const Map<String, IconData> _factorIcons = {
    'calories': Icons.local_fire_department,
    'protein': Icons.fitness_center,
    'carbs': Icons.bakery_dining,
    'fat': Icons.water_drop,
    'fiber': Icons.grass,
    'vitA': Icons.visibility,
    'vitC': Icons.wb_sunny,
    'vitD': Icons.wb_twilight,
    'vitE': Icons.spa,
    'b12': Icons.science,
    'calcium': Icons.local_drink,
    'iron': Icons.shield,
    'potassium': Icons.bolt,
    'magnesium': Icons.self_improvement,
    'zinc': Icons.verified_user,
  };

  void _applyData(Map<String, dynamic> data) {
    // ---- family ----
    final fam = data['family'] as Map<String, dynamic>? ?? {};
    _members
      ..clear()
      ..addAll(
        ((fam['members'] as List?) ?? []).whereType<Map>().map((m) {
          final w = m['weight_kg'], h = m['height_cm'], b = m['bmi'];
          return _FamilyMember(
            personNo: (m['person_no'] as num?)?.toInt() ?? 0,
            ageGroupId: (m['age_group_id'] ?? '').toString(),
            birthYear: (m['birth_year'] as num?)?.toInt() ?? 0,
            age: (m['age'] as num?)?.toInt() ?? 0,
            ageGroupName: (m['age_group_name'] ?? '').toString(),
            weightKg: w == null ? null : _d(w),
            heightCm: h == null ? null : _d(h),
            bmi: b == null ? null : _d(b),
          );
        }),
      );

    _ageGroupCounts
      ..clear()
      ..addEntries(
        ((fam['age_group_counts'] as Map?) ?? {}).entries.map(
          (e) => MapEntry(e.key.toString(), (e.value as num?)?.toInt() ?? 0),
        ),
      );

    // ---- period ----
    final per = data['period'] as Map<String, dynamic>? ?? {};
    _daysInMonth =
        (per['days_in_current_month'] as num?)?.toInt() ?? _daysInMonth;
    _daysElapsed =
        (per['days_elapsed_current_month'] as num?)?.toInt() ?? _daysElapsed;

    // ---- overall score ----
    final overall = data['overall'] as Map<String, dynamic>? ?? {};
    _healthScore = _d(overall['family_score_current_month_pct']);

    // ---- nutrition factors + category sources ----
    final factors = <_MeterFactor>[];
    final catNames = <String, String>{};
    final catKeys = <String, List<String>>{};
    final catFactorProducts = <String, Map<String, List<String>>>{};
    final catUnits = <String, Map<String, int>>{};

    for (final raw in (data['nutrition'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final n = raw.cast<String, dynamic>();
      final apiKey = (n['factor'] ?? '').toString();
      final key = _keyMap[apiKey] ?? apiKey;
      final c = n['current_month'] as Map<String, dynamic>? ?? {};
      final l = n['last_month'] as Map<String, dynamic>? ?? {};

      final sources = <_Contrib>[];
      for (final sr in (n['category_suggestions'] as List?) ?? const []) {
        if (sr is! Map) continue;
        final cs = sr.cast<String, dynamic>();
        final id = (cs['category_id'] ?? '').toString();
        if (id.isEmpty) continue;
        final unit = (cs['reference_unit'] ?? 'g').toString();
        final per100 = _d(cs['contribution_per_100']);
        if (per100 <= 0) continue;
        sources.add(_Contrib(id, per100, unit));
        catNames[id] = (cs['category_name'] ?? id).toString();
        (catKeys[id] ??= []).add(key);
        final prods = ((catFactorProducts[id] ??= {})[key] ??= <String>[]);
        for (final pn in (cs['top_products'] as List?) ?? const []) {
          final name = pn.toString();
          if (!prods.contains(name)) prods.add(name);
        }
        final u = (catUnits[id] ??= {});
        u[unit] = (u[unit] ?? 0) + 1;
      }

      factors.add(
        _MeterFactor(
          key,
          (n['label'] ?? apiKey).toString(),
          _factorIcons[key] ?? Icons.circle_outlined,
          (n['unit'] ?? '').toString(),
          _d(c['need']),
          _d(c['accomplished']),
          _d(l['accomplished']),
          sources,
          needLast: _d(l['need']),
          salesCurrent: _d(c['from_sales']),
          outsideCurrent: _d(c['from_outside']),
        ),
      );
    }
    _meterFactors = factors;

    // ---- popup detail per factor ----
    final details = <String, _FactorDetail>{};
    for (final raw in (data['nutrition'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final n = raw.cast<String, dynamic>();
      final apiKey = (n['factor'] ?? '').toString();
      final key = _keyMap[apiKey] ?? apiKey;
      _FactorPeriod period(dynamic v) {
        final m = (v is Map) ? v.cast<String, dynamic>() : <String, dynamic>{};
        return _FactorPeriod(
          need: _d(m['need']),
          monthlyNeed: _d(m['monthly_need']),
          accomplished: _d(m['accomplished']),
          fromSales: _d(m['from_sales']),
          fromOutside: _d(m['from_outside']),
          remaining: _d(m['remaining']),
          pct: _d(m['achievement_pct']),
        );
      }

      details[key] = _FactorDetail(
        advice: n['advice']?.toString(),
        current: period(n['current_month']),
        last: period(n['last_month']),
        suggestions:
            ((n['category_suggestions'] as List?) ?? const [])
                .whereType<Map>()
                .map((m) => m.cast<String, dynamic>())
                .map(
                  (m) => _CatSuggestion(
                    catId: (m['category_id'] ?? '').toString(),
                    name: (m['category_name'] ?? '').toString(),
                    per100: _d(m['contribution_per_100']),
                    refUnit: (m['reference_unit'] ?? 'g').toString(),
                    qtyToCoverGap: _d(m['estimated_quantity_to_cover_gap']),
                    practical: m['is_practical'] == true,
                    products:
                        ((m['top_products'] as List?) ?? const [])
                            .map((e) => e.toString())
                            .toList(),
                  ),
                )
                .toList(),
      );
    }
    _factorDetails = details;

    // ---- categories ----
    final advice = data['advice'] as Map<String, dynamic>? ?? {};
    final eatMore =
        ((advice['eat_more'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) => m.cast<String, dynamic>())
            .toList();
    for (final e in eatMore) {
      final id = (e['category_id'] ?? '').toString();
      if (id.isNotEmpty) catNames[id] = (e['category_name'] ?? id).toString();
    }
    _cats
      ..clear()
      ..addEntries(
        catNames.entries.map(
          (e) => MapEntry(e.key, _catFromApi(e.key, e.value)),
        ),
      );

    // ---- "Categories to improve" = advice.eat_more ----
    final tops = <_TopCat>[];
    for (final e in eatMore) {
      final id = (e['category_id'] ?? '').toString();
      if (!_cats.containsKey(id)) continue;
      final helps =
          ((e['helps'] as List?) ?? const []).map((x) => '$x').toSet();
      final keys =
          factors
              .where(
                (f) =>
                    helps.contains(f.name) &&
                    f.sources.any((s) => s.catId == id),
              )
              .map((f) => f.key)
              .toList();
      if (keys.isEmpty) continue;
      final units = catUnits[id] ?? {};
      var unit = 'g';
      var best = 0;
      units.forEach((u, c) {
        if (c > best) {
          best = c;
          unit = u;
        }
      });
      tops.add(
        _TopCat(
          id,
          keys,
          _productsFor(catFactorProducts[id], keys),
          unit: unit,
          message: e['message']?.toString(),
          helps: helps.toList(),
        ),
      );
    }
    _topCats = tops;
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: _mute),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Something went wrong',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _ink, fontSize: 14.5),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Try again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF176B3F),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // API: update_user_family
  // ---------------------------------------------------------------------------
  bool _savingFamily = false;

  List<Map<String, dynamic>> _familyPayload(List<_FamilyMember> list) {
    return [
      for (int i = 0; i < list.length; i++)
        {
          'person_no': i + 1,
          'birth_year': list[i].birthYear,
          if (list[i].weightKg != null) 'weight_kg': list[i].weightKg,
          if (list[i].heightCm != null) 'height_cm': list[i].heightCm,
        },
    ];
  }

  Future<bool> _saveFamily(List<_FamilyMember> updated) async {
    if (_savingFamily) return false;
    setState(() => _savingFamily = true);
    try {
      final res = await _apiService.callApi(
        requestTag: 'update_user_family',
        vcon: {
          'user_id': widget.userId,
          'family_members': _familyPayload(updated),
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(
          content['message'] ?? 'Could not update family details',
        );
      }
      if (!mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (content['message'] ?? 'Family details updated').toString(),
          ),
        ),
      );
      await _load(silent: true);
      if (mounted) setState(() => _savingFamily = false);
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() => _savingFamily = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_errMsg(e))));
      return false;
    }
  }

  Future<void> _openMemberSheet() async {
    final result = await showModalBottomSheet<List<_FamilyMember>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _MemberSheet(startNumber: _members.length + 1),
    );
    if (result == null || result.isEmpty) return;
    await _saveFamily([..._members, ...result]);
  }

  Future<void> _openLogSheet() async {
    final data = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _LogIntakeSheet(api: _apiService, userId: widget.userId),
    );
    if (data == null || !mounted) return;
    setState(() => _applyData(data));

    final oc = data['outside_consumption'] as Map<String, dynamic>? ?? {};
    final added = ((oc['added'] as List?) ?? const []).length;
    final dup = ((oc['duplicates'] as List?) ?? const []).length;
    final rej = ((oc['rejected'] as List?) ?? const []).length;
    final parts = <String>[
      if (added > 0) '$added added',
      if (dup > 0) '$dup already added',
      if (rej > 0) '$rej not accepted',
    ];
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(parts.isEmpty ? 'Updated' : parts.join(' · '))),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _screenBg,
      appBar: AppBar(
        backgroundColor: _screenBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 4,
        leadingWidth: 60,
        leading: Padding(
          padding: const EdgeInsets.only(left: 14),
          child: Center(
            child: InkWell(
              customBorder: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              onTap: () => Navigator.maybePop(context),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFD3DDD2),
                    width: 1.2,
                  ),
                ),
                child: const Icon(
                  Icons.chevron_left_rounded,
                  color: _ink,
                  size: 26,
                ),
              ),
            ),
          ),
        ),
        title: const Text(
          'Hyviun Family Wellness',
          style: TextStyle(
            color: _ink,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
      ),
      body:
          _loading
              ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF176B3F)),
              )
              : _error != null
              ? _buildError()
              : RefreshIndicator(
                onRefresh: () => _load(silent: true),
                color: const Color(0xFF176B3F),
                child: SingleChildScrollView(
                  controller: _pageScroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildScoreCard(),
                      _buildNutritionMeterSection(),
                      _buildIntakeSection(),
                      _buildMembersSection(),
                    ],
                  ),
                ),
              ),
    );
  }

  // ---------- Green card ----------
  Widget _buildScoreCard() {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0D4128), Color(0xFF176B3F), Color(0xFF1F8250)],
          stops: [0.0, 0.6, 1.0],
          begin: Alignment(-0.35, -1),
          end: Alignment(0.35, 1),
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F4A2E).withValues(alpha: 0.45),
            blurRadius: 30,
            offset: const Offset(0, 14),
            spreadRadius: -10,
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -70,
            top: -80,
            child: Container(
              width: 220,
              height: 220,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [Color(0x38C6F36B), Color(0x00C6F36B)],
                ),
              ),
            ),
          ),
          const Positioned(
            top: 34,
            right: 20,
            child: Icon(Icons.eco_outlined, size: 38, color: _lime),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [_buildHead(), _buildFactorGrid()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHead() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 16),
      child: Row(
        children: [
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: _lime.withValues(alpha: 0.18), blurRadius: 16),
              ],
            ),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: _healthScore / 100),
              duration: const Duration(milliseconds: 1000),
              curve: Curves.easeOut,
              builder: (context, value, _) {
                return CustomPaint(
                  painter: _ScoreRingPainter(value),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _healthScore >= 10
                              ? _healthScore.round().toString()
                              : _healthScore.toStringAsFixed(1),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 31,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'of 100',
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 11,
                            height: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Family health score',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.only(left: 12),
                  decoration: const BoxDecoration(
                    border: Border(left: BorderSide(color: _lime, width: 3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Small bites, big wins.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          letterSpacing: -0.2,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Every balanced meal counts.',
                        style: TextStyle(color: Colors.white60, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 44),
        ],
      ),
    );
  }

  Widget _buildFactorGrid() {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
      ),
      child: GridView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 22,
          mainAxisSpacing: 15,
          mainAxisExtent: 34,
        ),
        itemCount: _nutritionFactors.length,
        itemBuilder: (context, index) => _buildFactor(_nutritionFactors[index]),
      ),
    );
  }

  Widget _buildFactor(_Nutrient n) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(n.icon, size: 13, color: Colors.white70),
            const SizedBox(width: 6),
            Text(
              n.name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: _fmt(n.value),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextSpan(
                          text: '/${_fmt(n.target)} ${n.unit}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        _GlowBar(progress: n.progress, color: n.color),
      ],
    );
  }

  // ===========================================================================
  // BELOW THE DARK CARD
  // ===========================================================================

  Widget _sectionHeader(String title, {Widget? trailing, String? sub}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 0, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                    letterSpacing: -0.2,
                  ),
                ),
                if (sub != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    style: const TextStyle(color: _mute, fontSize: 12.5),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _addButton(String label, VoidCallback onTap) {
    return SizedBox(
      height: 36,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF176B3F),
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  BoxDecoration get _cardDeco => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: _line),
  );

  // ---------- Nutrition meter ----------
  Widget _buildNutritionMeterSection() {
    if (_meterFactors.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Nutrition meter',
          sub: 'Tap a nutrient for last month and category details',
          trailing: _addButton('Add', () => _openLogSheet()),
        ),
        ..._meterFactors.map(_buildMeterCard),
      ],
    );
  }

  static const Color _fromOrdersColor = Color(0xFF176B3F);
  static const Color _fromOutsideColor = Color(0xFF2F80C4);

  Widget _legendDot(Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(color: _mute, fontSize: 12)),
      ],
    );
  }

  Widget _splitBar(double need, double sales, double outside) {
    final n = need > 0 ? need : 1.0;
    final fo = (sales / n).clamp(0.0, 1.0);
    final fe = (outside / n).clamp(0.0, 1.0 - fo);
    final fr = (1.0 - fo - fe).clamp(0.0, 1.0);
    int fx(double v) => (v * 1000).round();
    Widget seg(double v, Color c) =>
        Expanded(flex: fx(v), child: Container(color: c));
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(
        height: 9,
        child: Row(
          children: [
            if (fx(fo) > 0) seg(fo, _fromOrdersColor),
            if (fx(fe) > 0) seg(fe, _fromOutsideColor),
            if (fx(fr) > 0) seg(fr, const Color(0xFFEDF1EC)),
          ],
        ),
      ),
    );
  }

  Widget _buildMeterCard(_MeterFactor f) {
    final d = _factorDetails[f.key];
    final cur = d?.current;
    final pct = _pct(f);
    final c = _meterColor(pct);
    final u = f.unit;
    final top = d?.topProducts ?? const <String>[];
    final remaining = cur?.remaining ?? math.max(_need(f) - _acc(f), 0);
    final met = remaining <= 0;
    const greenTile = Color(0xFFE3F1E6);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openNutritionDetail(f),
          borderRadius: BorderRadius.circular(24),
          child: Ink(
            padding: const EdgeInsets.all(16),
            decoration: _cardDeco,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        f.icon,
                        color: const Color(0xFF176B3F),
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        f.name,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: c.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${pct.toStringAsFixed(0)}%',
                        style: TextStyle(
                          color: c,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.chevron_right_rounded, color: _mute),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Flexible(
                            child: Text(
                              '${_amt(_acc(f))} $u',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'of ${_amt(_need(f))} $u needed',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _mute,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'Remaining',
                          style: TextStyle(color: _mute, fontSize: 12),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          met ? 'Goal met' : '${_amt(remaining)} $u',
                          style: TextStyle(
                            color: met ? _sOk : _sBad,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _splitBar(_need(f), cur?.fromSales ?? 0, cur?.fromOutside ?? 0),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    _legendDot(_fromOrdersColor, 'From orders'),
                    _legendDot(_fromOutsideColor, 'Eaten outside'),
                    _legendDot(const Color(0xFFD5DDD4), 'Remaining'),
                  ],
                ),
                const SizedBox(height: 14),
                if (top.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Top products',
                    style: TextStyle(
                      color: _mute,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children:
                        top
                            .take(6)
                            .map(
                              (p) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: greenTile,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  p,
                                  style: const TextStyle(
                                    color: _fromOrdersColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openNutritionDetail(_MeterFactor f) async {
    final d = _factorDetails[f.key];
    if (d == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _bg,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _NutritionDetailSheet(f: f, d: d),
    );
  }

  // ---------- Quick add card ----------
  Widget _buildIntakeSection() {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openLogSheet(),
          borderRadius: BorderRadius.circular(20),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            decoration: _cardDeco,
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Icon(
                    Icons.restaurant_rounded,
                    color: Color(0xFF176B3F),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Had something to eat?',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Add it and your meter updates.',
                        style: TextStyle(color: _mute, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF176B3F),
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF176B3F).withValues(alpha: 0.3),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------- Family members ----------
  static const Map<String, List<Color>> _groupColors = {
    'AG001': [Color(0xFFFCE4EC), Color(0xFFC2185B), Color(0xFFFFB3CF)],
    'AG002': [Color(0xFFE1EEFF), Color(0xFF1F5FA8), Color(0xFF9CCBFF)],
    'AG003': [Color(0xFFFFEFD2), Color(0xFFB7570F), Color(0xFFFFD27A)],
    'AG004': [Color(0xFFE3F3E6), Color(0xFF176B3F), Colors.white],
    'AG005': [Color(0xFFEDE7F6), Color(0xFF5E35B1), Color(0xFFD1B8FF)],
  };
  static const List<Color> _groupFallback = [
    Color(0xFFEFF3EE),
    Color(0xFF667A6E),
    Colors.white,
  ];

  String _plural(String name, int n) {
    if (n == 1) return name;
    if (name.toLowerCase() == 'child') return 'Children';
    return '${name}s';
  }

  Widget _buildMembersSection() {
    final names = <String, String>{
      for (final m in _members)
        if (m.ageGroupId.isNotEmpty) m.ageGroupId: m.ageGroupName,
    };
    final groups =
        (_ageGroupCounts.keys.where(
            (k) => (_ageGroupCounts[k] ?? 0) > 0,
          )).toList()
          ..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Family members',
          sub: _members.isEmpty ? null : '${_members.length} members',
          trailing: _addButton('Add', _savingFamily ? () {} : _openMemberSheet),
        ),
        if (_savingFamily)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(
              minHeight: 3,
              color: Color(0xFF176B3F),
            ),
          ),
        if (_members.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            decoration: _cardDeco,
            child: const Text(
              'No members yet. Tap Add to enter birth year, weight and height.',
              style: TextStyle(color: _mute, fontSize: 13, height: 1.4),
            ),
          )
        else ...[
          if (groups.isNotEmpty) _buildGroupSummary(groups, names),
          ..._members.asMap().entries.map(
            (e) => _buildMemberCard(e.key, e.value),
          ),
        ],
      ],
    );
  }

  Widget _buildGroupSummary(List<String> groups, Map<String, String> names) {
    final cells = <Widget>[];
    for (int i = 0; i < groups.length; i++) {
      final id = groups[i];
      final n = _ageGroupCounts[id] ?? 0;
      final c = (_groupColors[id] ?? _groupFallback)[2];
      if (i > 0) {
        cells.add(
          Container(
            width: 1,
            height: 34,
            color: Colors.white.withValues(alpha: 0.22),
          ),
        );
      }
      cells.add(
        Expanded(
          child: Column(
            children: [
              Text(
                '$n',
                style: TextStyle(
                  color: c,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _plural(names[id] ?? id, n),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0D4128), Color(0xFF176B3F), Color(0xFF1F8250)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -24,
            top: -30,
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            right: 40,
            bottom: -34,
            child: Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.07),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Row(children: cells),
          ),
        ],
      ),
    );
  }

  Widget _buildMemberCard(int index, _FamilyMember m) {
    Widget chip(String t, Color bg, Color fg) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        t,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );

    final gc = _groupColors[m.ageGroupId] ?? _groupFallback;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: Color(0xFFE8F5E9),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_rounded,
              color: Color(0xFF176B3F),
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Member ${m.personNo > 0 ? m.personNo : index + 1}',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (m.ageGroupName.isNotEmpty)
                      chip(m.ageGroupName, gc[0], gc[1]),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    '${m.age}',
                    '${m.birthYear}',
                    if (m.weightKg != null) '${_amt(m.weightKg!)} kg',
                    if (m.heightCm != null) '${_amt(m.heightCm!)} cm',
                    if (m.bmi != null) 'BMI ${m.bmi!.toStringAsFixed(1)}',
                  ].join(' \u00B7 '),
                  style: const TextStyle(
                    color: _mute,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Thin animated progress bar with glow ----------
class _GlowBar extends StatelessWidget {
  final double progress;
  final Color color;
  const _GlowBar({required this.progress, required this.color});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOut,
      builder: (context, v, _) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Container(
            height: 6,
            color: Colors.white.withValues(alpha: 0.16),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: v,
              child: Container(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.6),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------- Circular score ring painter ----------
class _ScoreRingPainter extends CustomPainter {
  final double progress;
  _ScoreRingPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 8.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);

    final track =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = Colors.white.withValues(alpha: 0.16);
    canvas.drawArc(rect, 0, 2 * math.pi, false, track);

    final arc =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..shader = const SweepGradient(
            colors: [Color(0xFFC6F36B), Color(0xFF4FD68A), Color(0xFFC6F36B)],
            transform: GradientRotation(-math.pi / 2),
          ).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress, false, arc);
  }

  @override
  bool shouldRepaint(covariant _ScoreRingPainter old) =>
      old.progress != progress;
}

// =============================================================================
// Data models
// =============================================================================

// Top products for only the factors a card is about, mixed round-robin
List<String> _productsFor(
  Map<String, List<String>>? byFactor,
  List<String> keys, {
  int max = 4,
}) {
  final out = <String>[];
  if (byFactor == null) return out;
  final lists = keys.map((k) => byFactor[k] ?? const <String>[]).toList();
  var i = 0;
  while (out.length < max) {
    var any = false;
    for (final l in lists) {
      if (i < l.length) {
        any = true;
        if (!out.contains(l[i]) && out.length < max) out.add(l[i]);
      }
    }
    if (!any) break;
    i++;
  }
  return out;
}

String _amt(double v) {
  if (v >= 100) return _fmt(v.round());
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(1);
}

class _Cat {
  final String id;
  final String name;
  final IconData icon;
  final Color bg;
  final Color fg;
  final double maxDayG;
  const _Cat(this.id, this.name, this.icon, this.bg, this.fg, this.maxDayG);
}

const Map<String, _Cat> _sampleCats = {
  'CAT001': _Cat(
    'CAT001',
    'Fruits',
    Icons.apple,
    Color(0xFFFFF3E0),
    Color(0xFFEF6C00),
    300,
  ),
  'CAT002': _Cat(
    'CAT002',
    'Vegetables',
    Icons.eco,
    Color(0xFFE8F5E9),
    Color(0xFF2E7D32),
    400,
  ),
  'CAT003': _Cat(
    'CAT003',
    'Whole Grains',
    Icons.bakery_dining,
    Color(0xFFFFF8E1),
    Color(0xFFB7791F),
    250,
  ),
  'CAT004': _Cat(
    'CAT004',
    'Pulses & Dal',
    Icons.rice_bowl,
    Color(0xFFF1F8E9),
    Color(0xFF558B2F),
    150,
  ),
  'CAT005': _Cat(
    'CAT005',
    'Nuts',
    Icons.grain,
    Color(0xFFFBE9E7),
    Color(0xFFD84315),
    40,
  ),
  'CAT006': _Cat(
    'CAT006',
    'Milk',
    Icons.local_drink,
    Color(0xFFE3F2FD),
    Color(0xFF1565C0),
    400,
  ),
  'CAT007': _Cat(
    'CAT007',
    'Non Veg',
    Icons.set_meal,
    Color(0xFFFFEBEE),
    Color(0xFFC62828),
    150,
  ),
  'CAT008': _Cat(
    'CAT008',
    'Oil',
    Icons.opacity,
    Color(0xFFFFFDE7),
    Color(0xFFF9A825),
    30,
  ),
};

final Map<String, _Cat> _cats = {};

_Cat _catFromApi(String id, String name) {
  final n = name.toLowerCase();
  IconData icon;
  Color bg, fg;
  double maxDay;
  if (n.contains('nut') || n.contains('dry')) {
    icon = Icons.grain;
    bg = const Color(0xFFFBE9E7);
    fg = const Color(0xFFD84315);
    maxDay = 40;
  } else if (n.contains('oil')) {
    icon = Icons.opacity;
    bg = const Color(0xFFFFFDE7);
    fg = const Color(0xFFF9A825);
    maxDay = 30;
  } else if (n.contains('milk') || n.contains('dairy')) {
    icon = Icons.local_drink;
    bg = const Color(0xFFE3F2FD);
    fg = const Color(0xFF1565C0);
    maxDay = 400;
  } else if (n.contains('non')) {
    icon = Icons.set_meal;
    bg = const Color(0xFFFFEBEE);
    fg = const Color(0xFFC62828);
    maxDay = 150;
  } else if (n.contains('veg')) {
    icon = Icons.eco;
    bg = const Color(0xFFE8F5E9);
    fg = const Color(0xFF2E7D32);
    maxDay = 400;
  } else if (n.contains('fruit')) {
    icon = Icons.apple;
    bg = const Color(0xFFFFF3E0);
    fg = const Color(0xFFEF6C00);
    maxDay = 300;
  } else if (n.contains('grain') ||
      n.contains('cereal') ||
      n.contains('rice')) {
    icon = Icons.bakery_dining;
    bg = const Color(0xFFFFF8E1);
    fg = const Color(0xFFB7791F);
    maxDay = 250;
  } else if (n.contains('pulse') || n.contains('dal')) {
    icon = Icons.rice_bowl;
    bg = const Color(0xFFF1F8E9);
    fg = const Color(0xFF558B2F);
    maxDay = 150;
  } else {
    icon = Icons.shopping_basket_rounded;
    bg = const Color(0xFFEFF3EE);
    fg = const Color(0xFF3F5A4A);
    maxDay = 200;
  }
  return _Cat(id, name, icon, bg, fg, maxDay);
}

class _CatIcon extends StatelessWidget {
  final _Cat cat;
  final double size;
  const _CatIcon(this.cat, this.size);

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(cat.icon, size: size * 0.8, color: cat.fg);
    final bust = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    final url = '${ApiService.categoryImageProxyUrl(cat.id)}&v=$bust';
    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.18),
          child: Image.network(
            url,
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Center(child: fallback),
            loadingBuilder:
                (_, child, event) =>
                    event == null ? child : Center(child: fallback),
          ),
        ),
      ),
    );
  }
}

class _Contrib {
  final String catId;
  final double per100;
  final String unit;
  const _Contrib(this.catId, this.per100, [this.unit = 'g']);
}

class _MeterFactor {
  final String key;
  final String name;
  final IconData icon;
  final String unit;
  final double need;
  final double accCurrent;
  final double accLast;
  final double needLast;
  final double salesCurrent;
  final double outsideCurrent;
  final List<_Contrib> sources;
  const _MeterFactor(
    this.key,
    this.name,
    this.icon,
    this.unit,
    this.need,
    this.accCurrent,
    this.accLast,
    this.sources, {
    this.needLast = 0,
    this.salesCurrent = 0,
    this.outsideCurrent = 0,
  });
}

List<_MeterFactor> _meterFactors = [];

class _TopCat {
  final String catId;
  final List<String> keys;
  final List<String> products;
  final String unit;
  final String? limitText;
  final String? message;
  final List<String> helps;
  const _TopCat(
    this.catId,
    this.keys,
    this.products, {
    this.unit = 'g',
    this.limitText,
    this.message,
    this.helps = const [],
  });
}

List<_TopCat> _topCats = [];

class _CatView {
  final _TopCat t;
  final _Cat cat;
  final List<_MeterFactor> factors;
  final double avg;
  const _CatView(this.t, this.cat, this.factors, this.avg);
}

// ---------- Nutrition meter detail (popup) ----------
class _FactorPeriod {
  final double need;
  final double monthlyNeed;
  final double accomplished;
  final double fromSales;
  final double fromOutside;
  final double remaining;
  final double pct;
  const _FactorPeriod({
    this.need = 0,
    this.monthlyNeed = 0,
    this.accomplished = 0,
    this.fromSales = 0,
    this.fromOutside = 0,
    this.remaining = 0,
    this.pct = 0,
  });
}

class _CatSuggestion {
  final String catId;
  final String name;
  final double per100;
  final String refUnit;
  final double qtyToCoverGap;
  final bool practical;
  final List<String> products;
  const _CatSuggestion({
    required this.catId,
    required this.name,
    required this.per100,
    required this.refUnit,
    required this.qtyToCoverGap,
    required this.practical,
    required this.products,
  });
}

class _FactorDetail {
  final String? advice;
  final _FactorPeriod current;
  final _FactorPeriod last;
  final List<_CatSuggestion> suggestions;
  const _FactorDetail({
    this.advice,
    required this.current,
    required this.last,
    required this.suggestions,
  });

  List<String> get topProducts {
    final out = <String>[];
    for (final c in suggestions) {
      for (final p in c.products) {
        if (!out.contains(p)) out.add(p);
      }
    }
    return out;
  }
}

Map<String, _FactorDetail> _factorDetails = {};

String _qty(double v, String unit) {
  if (v >= 1000) {
    return '${(v / 1000).toStringAsFixed(1)} ${unit == 'ml' ? 'L' : 'kg'}';
  }
  return '${_amt(v)} $unit';
}

class _NutritionDetailSheet extends StatelessWidget {
  final _MeterFactor f;
  final _FactorDetail d;
  const _NutritionDetailSheet({required this.f, required this.d});

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 0, 10),
    child: Text(
      t,
      style: const TextStyle(
        color: _ink,
        fontSize: 15.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
  );

  Widget _row(String label, String value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: _mute, fontSize: 13),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: _ink,
            fontSize: 13.5,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  Widget _chip(String t, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      t,
      style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );

  BoxDecoration get _box => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: _line),
  );

  Widget _periodCard(String title, _FactorPeriod p, {required bool current}) {
    final c = _meterColor(p.pct);
    final u = f.unit;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _box,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${p.pct.toStringAsFixed(p.pct >= 100 ? 0 : 1)}%',
                style: TextStyle(
                  color: c,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: (p.pct / 100).clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: _bg,
              valueColor: AlwaysStoppedAnimation(c),
            ),
          ),
          const SizedBox(height: 10),
          _row(current ? 'Need so far' : 'Need', '${_amt(p.need)} $u'),
          if (current) _row('Full month need', '${_amt(p.monthlyNeed)} $u'),
          _row('Accomplished', '${_amt(p.accomplished)} $u', bold: true),
          _row('From orders', '${_amt(p.fromSales)} $u'),
          _row('Eaten outside', '${_amt(p.fromOutside)} $u'),
          _row(
            'Remaining',
            p.remaining <= 0 ? 'Goal met' : '${_amt(p.remaining)} $u',
          ),
        ],
      ),
    );
  }

  Widget _catCard(_CatSuggestion c) {
    final cat = _cats[c.catId];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _box,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (cat != null)
                Container(
                  width: 38,
                  height: 38,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    color: cat.bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _CatIcon(cat, 26),
                ),
              Expanded(
                child: Text(
                  c.name,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              c.practical
                  ? _chip('Practical', const Color(0xFFE8F5E9), _sOk)
                  : _chip('Large amount', const Color(0xFFFFF1DC), _sMid),
            ],
          ),
          const SizedBox(height: 8),
          _row('${f.name} per 100 ${c.refUnit}', '${_amt(c.per100)} ${f.unit}'),
          _row('To cover the gap', _qty(c.qtyToCoverGap, c.refUnit)),
          if (c.products.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children:
                  c.products
                      .map((p) => _chip(p, const Color(0xFFEFF3EE), _mute))
                      .toList(),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: _line,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 8, 0),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(f.icon, color: const Color(0xFF176B3F), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    f.name,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: _mute),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if ((d.advice ?? '').trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        d.advice!,
                        style: const TextStyle(
                          color: _mute,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                  _title('Last month'),
                  _periodCard('Last month', d.last, current: false),
                  if (d.suggestions.isNotEmpty) ...[
                    _title('Category wise'),
                    ...d.suggestions.map(_catCard),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Family member
// =============================================================================
class _FamilyMember {
  final int personNo;
  final String ageGroupId;
  final int birthYear;
  final int age;
  final String ageGroupName;
  final double? weightKg;
  final double? heightCm;
  final double? bmi;

  const _FamilyMember({
    this.personNo = 0,
    this.ageGroupId = '',
    required this.birthYear,
    this.age = 0,
    this.ageGroupName = '',
    this.weightKg,
    this.heightCm,
    this.bmi,
  });
}

class _MemberForm {
  final TextEditingController birthYear = TextEditingController();
  final TextEditingController weight = TextEditingController();
  final TextEditingController height = TextEditingController();

  void dispose() {
    birthYear.dispose();
    weight.dispose();
    height.dispose();
  }
}

class _MemberSheet extends StatefulWidget {
  final int startNumber;
  const _MemberSheet({required this.startNumber});

  @override
  State<_MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends State<_MemberSheet> {
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final List<_MemberForm> _forms = [_MemberForm()];

  int get _thisYear => DateTime.now().year;

  @override
  void dispose() {
    for (final f in _forms) {
      f.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, {String? suffix, String? helper}) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      labelText: label,
      suffixText: suffix,
      helperText: helper,
      helperStyle: const TextStyle(color: _mute, fontSize: 11.5),
      filled: true,
      fillColor: _bg,
      labelStyle: const TextStyle(color: _mute, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: b(Colors.transparent),
      focusedBorder: b(const Color(0xFF176B3F), 1.6),
      errorBorder: b(_low),
      focusedErrorBorder: b(_low, 1.6),
    );
  }

  void _addAnother() {
    setState(() => _forms.add(_MemberForm()));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _removeForm(int i) {
    final f = _forms.removeAt(i);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => f.dispose());
  }

  String? _range(String? v, num min, num max, String label) {
    final n = num.tryParse(v ?? '');
    if (n == null) return 'Enter $label';
    if (n < min || n > max) return 'Check $label';
    return null;
  }

  String? _optRange(String? v, num min, num max, String label) {
    if (v == null || v.trim().isEmpty) return null;
    return _range(v, min, max, label);
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      _forms
          .map(
            (f) => _FamilyMember(
              birthYear: int.parse(f.birthYear.text),
              weightKg: double.tryParse(f.weight.text),
              heightCm: double.tryParse(f.height.text),
            ),
          )
          .toList(),
    );
  }

  Widget _fields(_MemberForm f) {
    final decimals = [
      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,1}')),
    ];
    return Column(
      children: [
        TextFormField(
          controller: f.birthYear,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          decoration: _dec('Birth year'),
          validator: (v) => _range(v, 1900, _thisYear, 'birth year'),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: f.weight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimals,
                decoration: _dec('Weight', suffix: 'kg', helper: 'Optional'),
                validator: (v) => _optRange(v, 1, 300, 'weight'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: f.height,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimals,
                decoration: _dec('Height', suffix: 'cm', helper: 'Optional'),
                validator: (v) => _optRange(v, 30, 250, 'height'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: _line,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Add family member',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                Tooltip(
                  message: 'Add another member',
                  child: InkWell(
                    onTap: _addAnother,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Color(0xFF176B3F),
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int i = 0; i < _forms.length; i++) ...[
                      if (i > 0) const SizedBox(height: 18),
                      Row(
                        children: [
                          Text(
                            'Member ${widget.startNumber + i}',
                            style: const TextStyle(
                              color: _mute,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          if (_forms.length > 1)
                            InkWell(
                              onTap: () => _removeForm(i),
                              borderRadius: BorderRadius.circular(8),
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: _mute,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _fields(_forms[i]),
                    ],
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF176B3F),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  _forms.length > 1
                      ? 'Save ${_forms.length} members'
                      : 'Save member',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Log what the customer consumed ----------
class _ProductHit {
  final String id;
  final String name;
  final String unitId;
  final String unitName;
  const _ProductHit(this.id, this.name, this.unitId, this.unitName);

  factory _ProductHit.fromJson(Map<String, dynamic> j) => _ProductHit(
    '${j['product_id'] ?? ''}',
    '${j['product_name'] ?? ''}',
    '${j['unit_id'] ?? ''}',
    '${j['unit_name'] ?? ''}',
  );
}

class _PickedRow {
  final _ProductHit hit;
  final TextEditingController qty = TextEditingController();
  _PickedRow(this.hit);
  double get q => double.tryParse(qty.text) ?? 0;
}

class _LogIntakeSheet extends StatefulWidget {
  final ApiService api;
  final String userId;
  const _LogIntakeSheet({required this.api, required this.userId});

  @override
  State<_LogIntakeSheet> createState() => _LogIntakeSheetState();
}

class _LogIntakeSheetState extends State<_LogIntakeSheet> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _debounce;
  int _reqSeq = 0;

  List<_ProductHit> _hits = [];
  bool _searching = false;
  String? _searchError;

  final List<_PickedRow> _rows = [];
  bool _saving = false;
  String? _saveError;

  bool get _canAdd =>
      !_saving && _rows.isNotEmpty && _rows.every((r) => r.q > 0);

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    for (final r in _rows) {
      r.qty.dispose();
    }
    super.dispose();
  }

  void _onSearchChanged(String v) {
    _debounce?.cancel();
    final q = v.trim();
    if (q.isEmpty) {
      _reqSeq++;
      setState(() {
        _hits = [];
        _searching = false;
        _searchError = null;
      });
      return;
    }
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    final seq = ++_reqSeq;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final res = await widget.api.callApi(
        requestTag: 'get_nutrition_product',
        vcon: {'search': q},
        requireAuth: true,
      );
      if (!mounted || seq != _reqSeq) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message'] ?? 'Search failed');
      }
      final list =
          ((content['products'] as List?) ?? const [])
              .whereType<Map>()
              .map((m) => _ProductHit.fromJson(Map<String, dynamic>.from(m)))
              .toList();
      setState(() {
        _hits = list;
        _searching = false;
      });
    } catch (_) {
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _hits = [];
        _searching = false;
        _searchError = 'Could not search right now. Try again.';
      });
    }
  }

  void _pick(_ProductHit h) {
    _debounce?.cancel();
    _reqSeq++;
    final already = _rows.any((r) => r.hit.id == h.id);
    setState(() {
      if (!already) _rows.add(_PickedRow(h));
      _search.clear();
      _hits = [];
      _searching = false;
      _searchError = null;
      _saveError = null;
    });
  }

  void _removeRow(_PickedRow r) {
    setState(() => _rows.remove(r));
    r.qty.dispose();
  }

  Future<void> _save() async {
    if (!_canAdd) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final res = await widget.api.callApi(
        requestTag: 'get_healthy_shopping_dashboard',
        vcon: {
          'user_id': widget.userId,
          'outside_consumption':
              _rows
                  .map((r) => {'product_id': r.hit.id, 'quantity': r.q})
                  .toList(),
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message'] ?? 'Could not add');
      }
      final data = content['data'] as Map<String, dynamic>? ?? {};
      if (!mounted) return;
      Navigator.pop(context, data);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'Could not add. Please try again.';
      });
    }
  }

  static const Color _bd = Color(0xFFE5E7EB);
  static const Color _soft = Color(0xFFF6F7F9);
  static const Color _accent = Color(0xFF176B3F);

  InputDecoration _fieldDeco({
    String? label,
    String? hint,
    Widget? prefix,
    Widget? suffix,
    String? suffixText,
    bool dense = false,
    double suffixGap = 0,
  }) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(dense ? 12 : 14),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF9AA3AE), fontSize: 14),
      suffix:
          suffixText == null
              ? null
              : Padding(
                padding: EdgeInsets.only(left: suffixGap),
                child: Text(
                  suffixText,
                  style: const TextStyle(color: _mute, fontSize: 13),
                ),
              ),
      prefixIcon: prefix,
      suffixIcon: suffix,
      isDense: dense,
      filled: true,
      fillColor: Colors.white,
      contentPadding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: dense ? 11 : 15,
      ),
      enabledBorder: b(_bd),
      disabledBorder: b(_bd),
      focusedBorder: b(_accent, 1.6),
    );
  }

  Widget _suggestions() {
    final q = _search.text.trim();
    if (q.isEmpty) return const SizedBox.shrink();

    Widget msg(String t) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Text(t, style: const TextStyle(color: _mute, fontSize: 13)),
    );

    Widget body;
    if (_searching && _hits.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.all(18),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    } else if (_searchError != null) {
      body = msg(_searchError!);
    } else if (_hits.isEmpty) {
      body = msg(_searching ? 'Searching...' : 'No products found');
    } else {
      body = ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 4),
        physics: const ClampingScrollPhysics(),
        itemCount: _hits.length,
        separatorBuilder:
            (_, __) => const Divider(height: 1, indent: 16, color: _soft),
        itemBuilder: (_, i) {
          final h = _hits[i];
          final picked = _rows.any((r) => r.hit.id == h.id);
          return InkWell(
            onTap: () => _pick(h),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          h.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w600,
                            fontSize: 14.5,
                          ),
                        ),
                        if (h.unitName.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'per ${h.unitName}',
                            style: const TextStyle(
                              color: _mute,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    picked ? Icons.check_circle : Icons.add_circle_outline,
                    size: 20,
                    color: picked ? _accent : const Color(0xFF9AA3AE),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: const BoxConstraints(maxHeight: 240),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _bd),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: body,
    );
  }

  Widget _rowCard(int index, _PickedRow r) {
    final unit = r.hit.unitName;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _bd),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _soft,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Text(
              '${index + 1}',
              style: const TextStyle(
                color: _ink,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.hit.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    height: 1.25,
                  ),
                ),
                if (unit.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'per $unit',
                    style: const TextStyle(color: _mute, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 92,
            child: TextField(
              controller: r.qty,
              enabled: !_saving,
              textAlign: TextAlign.right,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,3}')),
              ],
              onChanged: (_) => setState(() {}),
              style: const TextStyle(
                color: _ink,
                fontWeight: FontWeight.w600,
                fontSize: 14.5,
              ),
              decoration: _fieldDeco(
                hint: 'Qty',
                suffixText: unit.isEmpty ? null : unit,
                suffixGap: 8,
                dense: true,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 20, color: _mute),
            onPressed: _saving ? null : () => _removeRow(r),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFD9DDE3),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Add what you ate',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Search a product, then enter how much you had',
                        style: TextStyle(color: _mute, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: _mute),
                  onPressed: _saving ? null : () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _search,
                    focusNode: _searchFocus,
                    enabled: !_saving,
                    textInputAction: TextInputAction.search,
                    onChanged: _onSearchChanged,
                    style: const TextStyle(color: _ink, fontSize: 15),
                    decoration: _fieldDeco(
                      hint: 'Search product (e.g. almond)',
                      prefix: const Icon(Icons.search_rounded, color: _mute),
                      suffix:
                          _search.text.isEmpty
                              ? null
                              : IconButton(
                                icon: const Icon(
                                  Icons.cancel,
                                  size: 18,
                                  color: Color(0xFFB4BBC5),
                                ),
                                onPressed: () {
                                  _search.clear();
                                  _onSearchChanged('');
                                },
                              ),
                    ),
                  ),
                  _suggestions(),
                  if (_rows.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      'SELECTED  ·  ${_rows.length}',
                      style: const TextStyle(
                        color: _mute,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    ..._rows.asMap().entries.map(
                      (e) => _rowCard(e.key, e.value),
                    ),
                  ] else if (_search.text.trim().isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: Center(
                        child: Column(
                          children: const [
                            Icon(
                              Icons.restaurant_menu_rounded,
                              size: 34,
                              color: Color(0xFFC3C9D2),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Products you pick will appear here',
                              style: TextStyle(color: _mute, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_saveError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _saveError!,
                        style: const TextStyle(
                          color: Color(0xFFB3261E),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFF0F1F4))),
            ),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _canAdd ? _save : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFE5E7EB),
                  disabledForegroundColor: const Color(0xFF9AA3AE),
                  elevation: 0,
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child:
                    _saving
                        ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                        : Text(
                          _rows.length > 1
                              ? 'Add ${_rows.length} items'
                              : 'Add',
                        ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
