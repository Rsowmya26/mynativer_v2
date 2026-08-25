// lib/screens/admin/healthy_shopping_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

/// A small icon that gently pulses (scale in/out) forever — used to give
/// the "health" framing a bit of life without being distracting.
class _PulsingIcon extends StatefulWidget {
  final IconData icon;
  final Color color;
  final double size;
  const _PulsingIcon({required this.icon, required this.color, this.size = 16});

  @override
  State<_PulsingIcon> createState() => _PulsingIconState();
}

class _PulsingIconState extends State<_PulsingIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween(begin: 0.88, end: 1.12).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut)),
      child: Icon(widget.icon, size: widget.size, color: widget.color),
    );
  }
}

/// Fades + slides a child in on first build, with an optional stagger delay
/// — used to bring the category cards in one after another rather than all
/// popping in at once.
class _RevealIn extends StatefulWidget {
  final Widget child;
  final Duration delay;
  const _RevealIn({required this.child, this.delay = Duration.zero});

  @override
  State<_RevealIn> createState() => _RevealInState();
}

class _RevealInState extends State<_RevealIn> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () { if (mounted) _ctrl.forward(); });
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _ctrl,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic)),
        child: widget.child,
      ),
    );
  }
}

/// One family member as returned by get_healthy_shopping_dashboard /
/// accepted by update_user_family — only person_no + birth_year are ever
/// sent to the backend; age / age_group_name are derived server-side and
/// used here purely for display.
class _FamilyMember {
  final int personNo;
  final int birthYear;
  final int age;
  final String ageGroupId;
  final String ageGroupName;

  const _FamilyMember({
    required this.personNo,
    required this.birthYear,
    this.age = 0,
    this.ageGroupId = '',
    this.ageGroupName = '',
  });

  factory _FamilyMember.fromJson(Map<String, dynamic> j) => _FamilyMember(
    personNo:     (j['person_no'] is num) ? (j['person_no'] as num).toInt() : 0,
    birthYear:    (j['birth_year'] is num) ? (j['birth_year'] as num).toInt() : 0,
    age:          (j['age'] is num) ? (j['age'] as num).toInt() : 0,
    ageGroupId:   j['age_group_id']?.toString() ?? '',
    ageGroupName: j['age_group_name']?.toString() ?? '',
  );
}

/// One product-category row in the recommended-vs-purchased comparison.
class _CategoryRow {
  final String categoryId;
  final String categoryName;
  final String unitName;
  final double recommendedMonthlyQty;
  final double recommendedCurrentMonthToDateQty;
  final double recommendedLastMonthQty;
  final double purchasedCurrentMonthQty;
  final double purchasedLastMonthQty;
  final double? achievementCurrentMonthPct;
  final double? achievementLastMonthPct;

  const _CategoryRow({
    required this.categoryId,
    required this.categoryName,
    required this.unitName,
    required this.recommendedMonthlyQty,
    required this.recommendedCurrentMonthToDateQty,
    required this.recommendedLastMonthQty,
    required this.purchasedCurrentMonthQty,
    required this.purchasedLastMonthQty,
    required this.achievementCurrentMonthPct,
    required this.achievementLastMonthPct,
  });

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  static double? _dOrNull(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  factory _CategoryRow.fromJson(Map<String, dynamic> j) => _CategoryRow(
    categoryId:   j['product_category_id']?.toString() ?? '',
    categoryName: j['category_name']?.toString() ?? '',
    unitName:     j['unit_name']?.toString() ?? '',
    recommendedMonthlyQty:            _d(j['recommended_monthly_qty']),
    recommendedCurrentMonthToDateQty: _d(j['recommended_current_month_to_date_qty']),
    recommendedLastMonthQty:          _d(j['recommended_last_month_qty']),
    purchasedCurrentMonthQty:         _d(j['purchased_current_month_qty']),
    purchasedLastMonthQty:            _d(j['purchased_last_month_qty']),
    achievementCurrentMonthPct: _dOrNull(j['achievement_current_month_pct']),
    achievementLastMonthPct:    _dOrNull(j['achievement_last_month_pct']),
  );
}

class HealthyShoppingScreen extends StatefulWidget {
  final String userId;
  final String userName;

  const HealthyShoppingScreen({
    super.key,
    required this.userId,
    required this.userName,
  });

  @override
  State<HealthyShoppingScreen> createState() => _HealthyShoppingScreenState();
}

class _HealthyShoppingScreenState extends State<HealthyShoppingScreen> {
  final ApiService _apiService = ApiService();

  // ── Design tokens — matching add_collection_screen.dart's palette ─────────
  static const Color _white      = Color(0xFFFFFFFF);
  static const Color _accent     = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink        = Color(0xFF111318);
  static const Color _inkLight   = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface    = Color(0xFFF5F7FB);
  static const Color _border     = Color(0xFFE4E8F0);
  static const Color _success    = Color(0xFF10B981);
  static const Color _warning    = Color(0xFFD97706);
  static const Color _warningBg  = Color(0xFFFEF3C7);
  static const Color _danger     = Color(0xFFEF4444);

  bool _loading = true;
  String _error = '';

  int _memberCount = 0;
  List<_FamilyMember> _members = [];
  List<_CategoryRow> _categories = [];
  String _cmFrom = '', _cmTo = '', _lmFrom = '', _lmTo = '';
  double? _overallCmPct;
  double? _overallLmPct;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  // ── API ─────────────────────────────────────────────────────────────────────
  Future<void> _loadDashboard() async {
    setState(() { _loading = true; _error = ''; });
    try {
      final res = await _apiService.callApi(
        requestTag: 'get_healthy_shopping_dashboard',
        vcon: {'user_id': widget.userId},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        setState(() {
          _error   = content['message']?.toString() ?? 'Failed to load dashboard';
          _loading = false;
        });
        return;
      }
      final data = content['data'] as Map<String, dynamic>? ?? {};
      final family = data['family'] as Map<String, dynamic>? ?? {};
      final period = data['period'] as Map<String, dynamic>? ?? {};
      final overall = data['overall'] as Map<String, dynamic>? ?? {};
      final membersRaw = family['members'] as List? ?? [];
      final categoriesRaw = data['categories'] as List? ?? [];

      if (!mounted) return;
      setState(() {
        _memberCount = (family['member_count'] is num) ? (family['member_count'] as num).toInt() : 0;
        _members = membersRaw
            .whereType<Map>()
            .map((e) => _FamilyMember.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        _categories = categoriesRaw
            .whereType<Map>()
            .map((e) => _CategoryRow.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        final cm = period['current_month'] as Map<String, dynamic>? ?? {};
        final lm = period['last_month'] as Map<String, dynamic>? ?? {};
        _cmFrom = cm['from']?.toString() ?? '';
        _cmTo   = cm['to']?.toString() ?? '';
        _lmFrom = lm['from']?.toString() ?? '';
        _lmTo   = lm['to']?.toString() ?? '';
        _overallCmPct = (overall['achievement_current_month_pct'] is num)
            ? (overall['achievement_current_month_pct'] as num).toDouble() : null;
        _overallLmPct = (overall['achievement_last_month_pct'] is num)
            ? (overall['achievement_last_month_pct'] as num).toDouble() : null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() {
        _error   = 'Something went wrong. Please check your connection and try again.';
        _loading = false;
      });
    }
  }

  Future<bool> _saveFamily(List<int> birthYears) async {
    try {
      final familyMembers = <Map<String, dynamic>>[];
      for (var i = 0; i < birthYears.length; i++) {
        familyMembers.add({'person_no': i + 1, 'birth_year': birthYears[i]});
      }
      final res = await _apiService.callApi(
        requestTag: 'update_user_family',
        vcon: {
          'user_id': widget.userId,
          'family_members': familyMembers,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(content['message']?.toString() ?? 'Could not save family details'),
            backgroundColor: _danger,
            behavior: SnackBarBehavior.floating,
          ));
        }
        return false;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Family details saved'),
          backgroundColor: _success,
          behavior: SnackBarBehavior.floating,
        ));
      }
      await _loadDashboard();
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Something went wrong. Please check your connection and try again.'),
          behavior: SnackBarBehavior.floating,
        ));
      }
      return false;
    }
  }

  // ── Family add/edit form ────────────────────────────────────────────────────
  void _openFamilyForm() {
    HapticFeedback.lightImpact();
    final currentYear = DateTime.now().year;
    final controllers = _members.isNotEmpty
        ? _members.map((m) => TextEditingController(text: m.birthYear.toString())).toList()
        : [TextEditingController()];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        bool saving = false;
        String formError = '';
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: Container(
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 40, height: 4,
                      decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(2))),
                  const SizedBox(height: 14),
                  Row(children: [
                    const Icon(Icons.family_restroom_rounded, color: _accent, size: 18),
                    const SizedBox(width: 8),
                    Text(_members.isEmpty ? 'Add Family Details 👪' : 'Edit Family Details ✏️',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _ink)),
                  ]),
                  const SizedBox(height: 4),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Enter the birth year of each family member — this powers the nutrition suggestions below. 🎂',
                        style: TextStyle(fontSize: 11.5, color: _inkLight)),
                  ),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.42),
                    child: SingleChildScrollView(
                      child: Column(
                        children: List.generate(controllers.length, (i) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(children: [
                              Container(
                                width: 26, height: 26,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: _accentSoft, borderRadius: BorderRadius.circular(8)),
                                child: Text('${i + 1}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _accent)),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: controllers[i],
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: InputDecoration(
                                    labelText: 'Birth year (e.g. 1990)',
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
                                  ),
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              if (controllers.length > 1)
                                IconButton(
                                  icon: const Icon(Icons.remove_circle_outline_rounded, color: _danger, size: 20),
                                  onPressed: () => setSheetState(() => controllers.removeAt(i)),
                                ),
                            ]),
                          );
                        }),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: controllers.length >= 15
                          ? null
                          : () => setSheetState(() => controllers.add(TextEditingController())),
                      icon: const Icon(Icons.add_rounded, size: 16, color: _accent),
                      label: const Text('Add another member ➕', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _accent)),
                    ),
                  ),
                  if (formError.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(formError, style: const TextStyle(fontSize: 12, color: _danger)),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: saving ? null : () async {
                        final years = <int>[];
                        for (final c in controllers) {
                          final y = int.tryParse(c.text.trim());
                          if (y == null || y <= 1900 || y > currentYear) {
                            setSheetState(() => formError = 'Enter a valid birth year (1901–$currentYear) for every member');
                            return;
                          }
                          years.add(y);
                        }
                        setSheetState(() { saving = true; formError = ''; });
                        final ok = await _saveFamily(years);
                        if (ok && Navigator.canPop(ctx)) Navigator.pop(ctx);
                        else setSheetState(() => saving = false);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        elevation: 0,
                      ),
                      child: saving
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: _white))
                          : const Text('Save Family Details ✅', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _white)),
                    ),
                  ),
                ]),
              ),
            );
          },
        );
      },
    );
  }

  // ── Achievement colour scale ─────────────────────────────────────────────────
  Color _achColor(double? pct) {
    if (pct == null) return _inkLighter;
    if (pct >= 90) return _success;
    if (pct >= 50) return _warning;
    return _danger;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        foregroundColor: _ink,
        title: const Text('Healthy Shopping 🛒', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _ink)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: _inkLight),
            onPressed: _loading ? null : _loadDashboard,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _accent, strokeWidth: 2))
          : _error.isNotEmpty
          ? _buildErrorState()
          : RefreshIndicator(
        color: _accent,
        onRefresh: _loadDashboard,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _RevealIn(child: _buildFamilyCard()),
            const SizedBox(height: 14),
            if (_memberCount > 0) ...[
              _RevealIn(delay: const Duration(milliseconds: 80), child: _buildOverallCard()),
              const SizedBox(height: 14),
              _RevealIn(delay: const Duration(milliseconds: 140), child: _buildDisclaimer()),
              const SizedBox(height: 14),
              for (var i = 0; i < _categories.length; i++) _buildCategoryCard(_categories[i], i),
            ] else ...[
              _RevealIn(delay: const Duration(milliseconds: 80), child: _buildDisclaimer()),
            ],
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('😕', style: TextStyle(fontSize: 32)),
          const SizedBox(height: 10),
          Text(_error, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: _danger)),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _loadDashboard,
            icon: const Icon(Icons.refresh_rounded, size: 16, color: _white),
            label: const Text('Try Again', style: TextStyle(color: _white)),
            style: ElevatedButton.styleFrom(backgroundColor: _accent, elevation: 0),
          ),
        ]),
      ),
    );
  }

  // ── Family summary / add-prompt card ─────────────────────────────────────────
  Widget _buildFamilyCard() {
    final hasFamily = _memberCount > 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(color: _accentSoft, borderRadius: BorderRadius.circular(10)),
            child: Center(child: _PulsingIcon(icon: Icons.family_restroom_rounded, color: _accent, size: 18)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.userName.isNotEmpty ? widget.userName : 'Customer',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
            Text(hasFamily ? '👨‍👩‍👧‍👦 $_memberCount family member${_memberCount == 1 ? '' : 's'} on record'
                : '⚠️ No family details added yet',
                style: TextStyle(fontSize: 11.5, color: hasFamily ? _inkLight : _warning, fontWeight: hasFamily ? FontWeight.w500 : FontWeight.w700)),
          ])),
          if (hasFamily)
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _openFamilyForm,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: _accentSoft, borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: const [
                  Icon(Icons.edit_rounded, size: 13, color: _accent),
                  SizedBox(width: 4),
                  Text('Edit', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _accent)),
                ]),
              ),
            ),
        ]),
        if (!hasFamily) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _openFamilyForm,
              icon: const Icon(Icons.add_rounded, size: 18, color: _white),
              label: const Text('Add Family Details 👪', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _white)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _accent,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
            ),
          ),
        ] else ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: _members.map((m) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: _border)),
              child: Text('${m.ageGroupName.isNotEmpty ? m.ageGroupName : 'Member'} · ${m.age}y',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _ink)),
            );
          }).toList()),
        ],
      ]),
    );
  }

  Widget _buildOverallCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)]),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const _PulsingIcon(icon: Icons.favorite_rounded, color: Colors.white, size: 16),
          const SizedBox(width: 6),
          const Expanded(child: Text('How well is your family eating right now? 🍽️',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white70))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: _overallCmPct ?? 0),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => Text(_overallCmPct != null ? '${value.toStringAsFixed(0)}%' : '—',
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: _white)),
            ),
            Text('of what\'s healthy for your family so far', style: TextStyle(fontSize: 11, color: Colors.white.withOpacity(0.85))),
          ])),
          Container(width: 1, height: 40, color: Colors.white.withOpacity(0.25)),
          const SizedBox(width: 14),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: _overallLmPct ?? 0),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => Text(_overallLmPct != null ? '${value.toStringAsFixed(0)}%' : '—',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _white)),
            ),
            Text('last month', style: TextStyle(fontSize: 11, color: Colors.white.withOpacity(0.8))),
          ]),
        ]),
      ]),
    );
  }

  Widget _buildDisclaimer() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _warningBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _warning.withOpacity(0.25)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _PulsingIcon(icon: Icons.eco_rounded, color: _warning, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '💡 These numbers are a guide, not a rule. They show what\'s recommended for your family\'s '
                'ages, based on your recent purchases. Buy a little, eat well, stay healthy. 🌱',
            style: TextStyle(fontSize: 11.5, color: _ink.withOpacity(0.75), height: 1.4, fontWeight: FontWeight.w500),
          ),
        ),
      ]),
    );
  }

  Widget _buildCategoryCard(_CategoryRow c, int index) {
    final pct = c.achievementCurrentMonthPct;
    final barPct = (pct == null) ? 0.0 : (pct / 100).clamp(0.0, 1.0);
    final color = _achColor(pct);
    return _RevealIn(
      delay: Duration(milliseconds: 60 * index),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(c.categoryName,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _ink))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
              child: Text(pct != null ? '${pct.toStringAsFixed(0)}%' : '—',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
            ),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: barPct),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => LinearProgressIndicator(
                value: value, minHeight: 7,
                backgroundColor: _surface,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('🎯 Recommended', style: TextStyle(fontSize: 10, color: _inkLighter, fontWeight: FontWeight.w600)),
                Text('${_fmtQty(c.recommendedCurrentMonthToDateQty)} ${c.unitName}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _ink)),
              ]),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('🛒 Bought', style: TextStyle(fontSize: 10, color: _inkLighter, fontWeight: FontWeight.w600)),
                Text('${_fmtQty(c.purchasedCurrentMonthQty)} ${c.unitName}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _ink)),
              ]),
            ),
          ]),
          const SizedBox(height: 6),
          Text(_statusLine(c, pct, index),
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 6),
          Text('Last month: bought ${_fmtQty(c.purchasedLastMonthQty)} ${c.unitName}, recommended ${_fmtQty(c.recommendedLastMonthQty)} ${c.unitName}.',
              style: const TextStyle(fontSize: 10.5, color: _inkLighter)),
        ]),
      ),
    );
  }

  /// A short, plain-English line describing this category's status. Picks
  /// from a few different phrasings per achievement bucket (rotating by
  /// [index]) so categories in the same bucket don't all read identically.
  String _statusLine(_CategoryRow c, double? pct, int index) {
    if (pct == null) {
      return '🛍️ No purchases yet this month.';
    }
    if (pct >= 100) {
      const lines = ['🎉 Completed for this month.', '✅ Done — target met.', '🌟 Great job, fully covered.'];
      return lines[index % lines.length];
    }
    if (pct >= 90) {
      const lines = ['👏 Almost there — buy a little more.', '🔥 Very close to the target.'];
      return lines[index % lines.length];
    }
    if (pct >= 50) {
      const lines = ['💪 Halfway there — keep going.', '👍 Good start, buy a bit more.'];
      return lines[index % lines.length];
    }
    const lines = ['🛒 Buy more to stay healthy.', '⚠️ Falling behind — top it up.', '📉 Needs more this month.'];
    return lines[index % lines.length];
  }

  String _fmtQty(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2);
  }
}