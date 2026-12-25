// lib/screens/package/category_available_days_screen.dart
//
// Category Available Days Screen — mirrors the CategoryAvailableDays.json
// data viewer. Shows each category with its delivery days, slots, and a
// summary of which categories support DAILY delivery (all 7 days).
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 1 — CONSTANTS & THEME (matches package_activation.dart)
// ─────────────────────────────────────────────────────────────────────────────

class _C {
  static const white = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF2F4FA);
  static const ink = Color(0xFF111318);
  static const inkLight = Color(0xFF6B7280);
  static const inkLighter = Color(0xFF9AA1AC);
  static const border = Color(0xFFE4E8F0);
  static const primary = Color(0xFF3B6FFF);
  static const primaryDeep = Color(0xFF6C4EFF);
  static const primarySoft = Color(0xFFEAEEFF);
  static const success = Color(0xFF10B981);
  static const danger = Color(0xFFEF4444);
  static const warning = Color(0xFFF59E0B);
}

const List<String> kWeekDaysSundayFirst = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 2 — MODELS
// ─────────────────────────────────────────────────────────────────────────────

class AvailableSlot {
  final String slotId;
  final String slotName;

  const AvailableSlot({required this.slotId, required this.slotName});

  factory AvailableSlot.fromJson(Map<String, dynamic> j) => AvailableSlot(
    slotId: j['slot_id']?.toString() ?? '',
    slotName: j['slot_name']?.toString() ?? '',
  );
}

class CategoryAvailableDays {
  final String categoryId;
  final String categoryName;
  final List<String> availableDays;
  final List<AvailableSlot> availableSlots;

  const CategoryAvailableDays({
    required this.categoryId,
    required this.categoryName,
    required this.availableDays,
    required this.availableSlots,
  });

  factory CategoryAvailableDays.fromJson(Map<String, dynamic> j) {
    return CategoryAvailableDays(
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      availableDays:
          (j['available_days'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      availableSlots:
          (j['available_slots'] as List?)
              ?.whereType<Map>()
              .map((e) => AvailableSlot.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
    );
  }

  bool get hasAllDays => availableDays.length == 7;

  bool isDayAvailable(String day) => availableDays.contains(day);
}

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 3 — REPOSITORY (singleton, loads from assets)
// ─────────────────────────────────────────────────────────────────────────────

class CategoryAvailableDaysRepository {
  static final CategoryAvailableDaysRepository _instance =
      CategoryAvailableDaysRepository._internal();
  factory CategoryAvailableDaysRepository() => _instance;
  CategoryAvailableDaysRepository._internal();

  final Map<String, CategoryAvailableDays> _categoryMap = {};
  List<CategoryAvailableDays> _allCategories = [];
  bool _isLoaded = false;

  Future<void> load() async {
    if (_isLoaded) return;
    try {
      final raw = await rootBundle.loadString(
        'assets/data/CategoryAvailableDays.json',
      );
      final List<dynamic> arr = json.decode(raw);
      _allCategories =
          arr
              .whereType<Map>()
              .map(
                (e) =>
                    CategoryAvailableDays.fromJson(e.cast<String, dynamic>()),
              )
              .toList();
      for (final c in _allCategories) {
        _categoryMap[c.categoryId] = c;
      }
      _isLoaded = true;
    } catch (_) {
      _isLoaded = true;
    }
  }

  List<CategoryAvailableDays> get all => _allCategories;

  CategoryAvailableDays? getCategory(String categoryId) =>
      _categoryMap[categoryId];

  List<String> getAvailableDays(String categoryId) {
    final c = _categoryMap[categoryId];
    if (c != null && c.availableDays.isNotEmpty) return c.availableDays;
    return kWeekDaysSundayFirst;
  }

  bool canUseDailyRule(String categoryId) {
    final c = _categoryMap[categoryId];
    return c != null && c.hasAllDays;
  }

  String getCategoryName(String categoryId) =>
      _categoryMap[categoryId]?.categoryName ?? '';

  List<CategoryAvailableDays> get dailyCategories =>
      _allCategories.where((c) => c.hasAllDays).toList();

  List<CategoryAvailableDays> get weekdayCategories =>
      _allCategories.where((c) => !c.hasAllDays).toList();
}

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 4 — MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class CategoryAvailableDaysScreen extends StatefulWidget {
  const CategoryAvailableDaysScreen({super.key});

  @override
  State<CategoryAvailableDaysScreen> createState() =>
      _CategoryAvailableDaysScreenState();
}

class _CategoryAvailableDaysScreenState
    extends State<CategoryAvailableDaysScreen> {
  final CategoryAvailableDaysRepository _repo =
      CategoryAvailableDaysRepository();
  final TextEditingController _searchCtrl = TextEditingController();

  bool _loading = true;
  String _search = '';
  String _filter = 'all'; // 'all' | 'daily' | 'weekday'

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    await _repo.load();
    if (!mounted) return;
    setState(() => _loading = false);
  }

  List<CategoryAvailableDays> get _filtered {
    var list = _repo.all;
    if (_filter == 'daily') {
      list = list.where((c) => c.hasAllDays).toList();
    } else if (_filter == 'weekday') {
      list = list.where((c) => !c.hasAllDays).toList();
    }
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      list =
          list.where((c) {
            return c.categoryName.toLowerCase().contains(q) ||
                c.categoryId.toLowerCase().contains(q);
          }).toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildFilterBar(),
            Expanded(
              child:
                  _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _buildBody(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _C.white,
        border: Border(bottom: BorderSide(color: _C.border)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _C.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: _C.ink,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_C.primary, _C.primaryDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              color: _C.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Category Delivery Days',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _C.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  'Available days & slots per category',
                  style: TextStyle(fontSize: 11.5, color: _C.inkLight),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      color: _C.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        children: [
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _C.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _C.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 19, color: _C.inkLight),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Search category...',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    style: const TextStyle(fontSize: 13, color: _C.ink),
                    onChanged: (v) => setState(() => _search = v.trim()),
                  ),
                ),
                if (_searchCtrl.text.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _searchCtrl.clear();
                      setState(() => _search = '');
                    },
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _C.inkLight,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip('All', 'all', Icons.apps_rounded),
                const SizedBox(width: 6),
                _filterChip(
                  'DAILY (7 Days)',
                  'daily',
                  Icons.all_inclusive_rounded,
                ),
                const SizedBox(width: 6),
                _filterChip(
                  'WEEKDAY Only',
                  'weekday',
                  Icons.event_busy_rounded,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String value, IconData icon) {
    final active = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? _C.primary : _C.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? _C.primary : _C.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: active ? _C.white : _C.inkLight),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: active ? _C.white : _C.inkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    final list = _filtered;
    if (list.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_rounded, size: 44, color: _C.inkLight),
            SizedBox(height: 12),
            Text('No categories found', style: TextStyle(color: _C.inkLight)),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _CategoryCard(cat: list[i]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 5 — CATEGORY CARD
// ─────────────────────────────────────────────────────────────────────────────

class _CategoryCard extends StatelessWidget {
  final CategoryAvailableDays cat;
  const _CategoryCard({required this.cat});

  static const Map<String, String> _categoryEmojis = {
    'PCID_00001': '🥛',
    'PCID_00002': '🥬',
    'PCID_00003': '🌾',
    'PCID_00004': '🛢️',
    'PCID_00005': '🥜',
    'PCID_00006': '🍎',
    'PCID_00007': '🍚',
    'PCID_00008': '🍗',
    'PCID_00009': '🌱',
    'PCID_00010': '🌾',
    'PCID_00011': '🍚',
    'PCID_00013': '🥫',
    'PCID_00014': '🏠',
    'PCID_00015': '🥣',
    'PCID_00016': '🌿',
    'PCID_00017': '🍔',
    'PCID_00018': '🐾',
    'PCID_00019': '🍞',
    'PCID_00020': '🧈',
    'PCID_00021': '🌶️',
    'PCID_00022': '📦',
    'PCID_00023': '🍫',
    'PCID_00024': '🧪',
    'PCID_00025': '🎁',
  };

  @override
  Widget build(BuildContext context) {
    final emoji = _categoryEmojis[cat.categoryId] ?? '🛍️';
    final isDaily = cat.hasAllDays;

    return Container(
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _C.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _C.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(emoji, style: const TextStyle(fontSize: 21)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cat.categoryName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _C.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cat.categoryId,
                        style: const TextStyle(
                          fontSize: 11,
                          color: _C.inkLight,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color:
                        isDaily
                            ? _C.success.withOpacity(0.12)
                            : _C.warning.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color:
                          isDaily
                              ? _C.success.withOpacity(0.3)
                              : _C.warning.withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isDaily
                            ? Icons.all_inclusive_rounded
                            : Icons.event_busy_rounded,
                        size: 11,
                        color: isDaily ? _C.success : _C.warning,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isDaily ? 'DAILY' : 'WEEKDAY',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: isDaily ? _C.success : _C.warning,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Days strip
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'AVAILABLE DAYS',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: _C.inkLighter,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children:
                      kWeekDaysSundayFirst.map((day) {
                        final active = cat.availableDays.contains(day);
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: active ? _C.primary : _C.surface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: active ? _C.primary : _C.border,
                            ),
                          ),
                          child: Text(
                            day.substring(0, 3),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: active ? _C.white : _C.inkLighter,
                            ),
                          ),
                        );
                      }).toList(),
                ),
                const SizedBox(height: 6),
                Text(
                  '${cat.availableDays.length} of 7 days',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: _C.inkLight,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          // Slots
          if (cat.availableSlots.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              decoration: const BoxDecoration(
                color: Color(0xFFFAFBFF),
                border: Border(top: BorderSide(color: Color(0xFFF0F0F5))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${cat.availableSlots.length} SLOTS',
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: _C.inkLighter,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children:
                        cat.availableSlots.map((s) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _C.primarySoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 10,
                                  color: _C.primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  s.slotName,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: _C.primary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
