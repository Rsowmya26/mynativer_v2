// lib/screens/commercial/CommercialScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// COMMERCIAL SCREEN
//
// APIs used:
//   • get_slots        → list of delivery slots, powers the slot dropdown
//                         (same API/model used by PackingScreen)
//   • get_commercial    → paginated commercial bill list, filtered by
//                         bill_date / slot_id / search
//   • user_dropdown_list → user autocomplete for the Add dialog
//   • add_commercial    → create a new commercial bill (now includes
//                         slot_id / slot_name, same as the list filter)
//
// Features:
//   • Date picker + Slot dropdown (loaded from get_slots, defaults to
//     "All Slots") — replaces the old AM/PM session toggle, same pattern
//     as PackingScreen
//   • Real-time search with debounce → triggers backend search + resets page
//   • Paginated list (prev / next), same shape as PackingScreen
//   • List commercial bills (user id, name, product, qty, rate, price, slot)
//   • Add commercial bill via dialog (user autocomplete, product dropdown,
//     slot dropdown, qty / rate / price fields)
//   • product_category fixed to Milk / PCID_00001
//   • staff_id / staff_name sourced from session (acon)
//   • bill_date / bill_noon sourced from current selected date/session at add time
//   • slot_id / slot_name sourced from the selected slot at add time
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../Packing/PackingScreen.dart' show Slot;

// ─── Design tokens (matches ProjectionScreen / PackingScreen palette) ─────────
const Color _kBg = Color(0xFFF2F4FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kAccent = Color(0xFF3B6FFF);
const Color _kAccentSoft = Color(0xFFEAEEFF);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kPrimary = Color(0xFF6366F1);

// ─── Static product catalogue ─────────────────────────────────────────────────
class _Product {
  final String productId;
  final String productName;
  final String unitId;
  final String unitName;
  final String qsProductId;
  final String qsProductName;

  const _Product({
    required this.productId,
    required this.productName,
    required this.unitId,
    required this.unitName,
    required this.qsProductId,
    required this.qsProductName,
  });
}

const _kProducts = [
  _Product(
    productId: 'PID_00001',
    productName: 'Regular Milk',
    unitId: 'UID_00001',
    unitName: 'Ltr',
    qsProductId: 'QPID_00001',
    qsProductName: 'Regular Milk',
  ),
  _Product(
    productId: 'PID_00002',
    productName: 'Buffalo Milk',
    unitId: 'UID_00001',
    unitName: 'Ltr',
    qsProductId: 'QPID_00002',
    qsProductName: 'Buffalo Milk',
  ),
];

// ─── Data model ───────────────────────────────────────────────────────────────
class CommercialBill {
  final String billId;
  final String userId;
  final String userName;
  final String productName;
  final String unitName;
  final double qty;
  final double rate;
  final double price;
  final String billDate;
  final String billNoon;
  final String slotId;
  final String slotName;
  final String staffName;
  final String createdAt;

  const CommercialBill({
    required this.billId,
    required this.userId,
    required this.userName,
    required this.productName,
    required this.unitName,
    required this.qty,
    required this.rate,
    required this.price,
    required this.billDate,
    required this.billNoon,
    required this.slotId,
    required this.slotName,
    required this.staffName,
    required this.createdAt,
  });

  factory CommercialBill.fromJson(Map<String, dynamic> j) => CommercialBill(
    billId: j['bill_id']?.toString() ?? '',
    userId: j['user_id']?.toString() ?? '',
    userName: j['username']?.toString() ?? '',
    productName: j['product_name']?.toString() ?? '',
    unitName: j['unit_name']?.toString() ?? '',
    qty: double.tryParse(j['qty']?.toString() ?? '0') ?? 0,
    rate: double.tryParse(j['rate']?.toString() ?? '0') ?? 0,
    price: double.tryParse(j['price']?.toString() ?? '0') ?? 0,
    billDate: j['bill_date']?.toString() ?? '',
    billNoon: j['bill_noon']?.toString() ?? '',
    slotId: j['slot_id']?.toString() ?? '',
    slotName: j['slot_name']?.toString() ?? '',
    staffName: j['staff_name']?.toString() ?? '',
    createdAt: j['created_at']?.toString() ?? '',
  );
}

// ─── Pagination (same shape as PackingScreen's get_packing_history) ──────────
class _Pagination {
  final int currentPage;
  final int pageSize;
  final int totalRecords;
  final int totalPages;
  final bool hasNext;
  final bool hasPrev;

  const _Pagination({
    required this.currentPage,
    required this.pageSize,
    required this.totalRecords,
    required this.totalPages,
    required this.hasNext,
    required this.hasPrev,
  });

  factory _Pagination.empty() => const _Pagination(
    currentPage: 1,
    pageSize: 10,
    totalRecords: 0,
    totalPages: 0,
    hasNext: false,
    hasPrev: false,
  );

  factory _Pagination.fromJson(Map<String, dynamic> j) => _Pagination(
    currentPage: int.tryParse(j['page']?.toString() ?? '') ?? 1,
    pageSize: int.tryParse(j['page_size']?.toString() ?? '') ?? 10,
    totalRecords: int.tryParse(j['total']?.toString() ?? '') ?? 0,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '') ?? 0,
    hasNext: j['has_next'] == true,
    hasPrev: j['has_prev'] == true,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// COMMERCIAL SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class CommercialScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  const CommercialScreen({super.key, required this.employee});

  @override
  State<CommercialScreen> createState() => _CommercialScreenState();
}

class _CommercialScreenState extends State<CommercialScreen> {
  final ApiService _apiService = ApiService();

  // ─── Staff identity (loaded from SharedPreferences via getAuthContext) ────────
  String _staffId = '';
  String _staffName = '';

  List<CommercialBill> _bills = [];
  bool _isLoading = true;
  String _errorMessage = '';

  late DateTime _selectedDate;
  String _selectedNoon = 'AM';

  // ─── Slot state (replaces the old AM/PM toggle) — same pattern/API as
  // PackingScreen: loaded from get_slots, '' = "All Slots" (the default). ───
  List<Slot> _slots = [];
  String _selectedSlotId = '';
  bool _slotsLoading = false;

  // ─── Search + pagination (same shape as PackingScreen's get_packing_history) ─
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  _Pagination _pagination = _Pagination.empty();
  int _currentPage = 1;
  static const int _perPage = 10;

  // ─── helpers ────────────────────────────────────────────────────────────────

  String get _formattedDate =>
      '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';

  String get _displayDate {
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
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${days[_selectedDate.weekday - 1]}, ${months[_selectedDate.month - 1]} ${_selectedDate.day}';
  }

  String _getCurrentNoon() {
    final h = DateTime.now().hour;
    return h < 12 ? 'AM' : 'PM';
  }

  // ─── lifecycle ──────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _selectedNoon = _getCurrentNoon();
    _loadStaffData();
    _loadSlots();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Slots (dropdown replacing the old AM/PM toggle) ────────────────────────
  // Same API/model as PackingScreen: GET get_slots → List<Slot>.
  Future<void> _loadSlots() async {
    if (!mounted) return;
    setState(() => _slotsLoading = true);
    try {
      final data = await _apiService.callApi(
        requestTag: 'get_slots',
        vcon: const {},
        requireAuth: true,
      );
      final contentMap = data['content'] as Map<String, dynamic>? ?? {};
      final rawList =
          (contentMap['data'] as List? ?? []).whereType<Map<String, dynamic>>();
      final slots = rawList.map((j) => Slot.fromJson(j)).toList();
      // Slot stays on "All Slots" ('') — the list loads every slot, unfiltered.
      if (mounted) {
        setState(() {
          _slots = slots;
          _slotsLoading = false;
        });
      }
    } catch (_) {
      // If slots fail to load, the dropdown just stays on "All Slots".
      if (mounted) setState(() => _slotsLoading = false);
    }
    _loadCommercials();
  }

  // ── Search (debounced, resets to page 1 like PackingScreen) ────────────────
  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      setState(() => _currentPage = 1);
      _loadCommercials();
    });
  }

  void _onSlotChanged(String slotId) {
    setState(() {
      _selectedSlotId = slotId;
      _currentPage = 1;
    });
    _loadCommercials();
  }

  /// Currently selected slot object (null when "All Slots" or not found).
  Slot? get _selectedSlot {
    if (_selectedSlotId.isEmpty) return null;
    final match = _slots.where((s) => s.slotId == _selectedSlotId);
    return match.isNotEmpty ? match.first : null;
  }

  // ── Pagination ───────────────────────────────────────────────────────────
  void _nextPage() {
    if (!_pagination.hasNext) return;
    setState(() => _currentPage++);
    _loadCommercials();
  }

  void _prevPage() {
    if (!_pagination.hasPrev) return;
    setState(() => _currentPage--);
    _loadCommercials();
  }

  // ─── Load staff identity from SharedPreferences (source of truth) ─────────
  Future<void> _loadStaffData() async {
    final auth = await _apiService.getAuthContext();
    if (!mounted) return;
    setState(() {
      _staffId =
          (auth['employee_id']?.isNotEmpty == true)
              ? auth['employee_id']!
              : widget.employee['employee_id']?.toString() ?? '';
      _staffName =
          (auth['employee_name']?.isNotEmpty == true)
              ? auth['employee_name']!
              : widget.employee['employee_name']?.toString() ?? '';
    });
    print('👤 Staff loaded → ID: $_staffId  Name: $_staffName');
  }

  // ─── API ────────────────────────────────────────────────────────────────────

  Future<void> _loadCommercials() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final vcon = <String, dynamic>{
        'bill_date': _formattedDate,
        'page': _currentPage,
        'per_page': _perPage,
        'search': _searchCtrl.text.trim(),
      };
      if (_selectedSlotId.isNotEmpty) vcon['slot_id'] = _selectedSlotId;

      final resp = await _apiService.callApi(
        requestTag: 'get_commercial',
        vcon: vcon,
        requireAuth: true,
      );
      final content = resp['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to load');
      }
      final rawBills = content['bills'] as List<dynamic>? ?? [];
      final pag =
          content['pagination'] != null
              ? _Pagination.fromJson(
                content['pagination'] as Map<String, dynamic>,
              )
              : _Pagination.empty();
      if (!mounted) return;
      setState(() {
        _bills =
            rawBills
                .map((e) => CommercialBill.fromJson(e as Map<String, dynamic>))
                .toList();
        _pagination = pag;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<List<Map<String, dynamic>>> _fetchUsers() async {
    try {
      final resp = await _apiService.callApi(
        requestTag: 'user_dropdown_list',
        vcon: {},
        requireAuth: true,
      );
      final content = resp['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) return [];
      final users = content['users'] as List<dynamic>? ?? [];
      // Normalise: API returns first_name → expose as user_name for display
      return users.cast<Map<String, dynamic>>().map((u) {
        return {...u, 'user_name': u['first_name']?.toString() ?? ''};
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _addCommercial(Map<String, dynamic> payload) async {
    await _apiService.callApi(
      requestTag: 'add_commercial',
      vcon: payload,
      requireAuth: true,
    );
  }

  // ─── date picker ────────────────────────────────────────────────────────────

  // ─── date navigation ────────────────────────────────────────────────────────

  void _prevDate() {
    setState(() {
      _selectedDate = _selectedDate.subtract(const Duration(days: 1));
      _currentPage = 1;
    });
    _loadCommercials();
  }

  void _nextDate() {
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final selectedOnly = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    if (selectedOnly.isBefore(todayOnly)) {
      setState(() {
        _selectedDate = _selectedDate.add(const Duration(days: 1));
        _currentPage = 1;
      });
      _loadCommercials();
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(
              ctx,
            ).copyWith(colorScheme: const ColorScheme.light(primary: _kAccent)),
            child: child!,
          ),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _currentPage = 1;
      });
      _loadCommercials();
    }
  }

  // ─── add dialog ─────────────────────────────────────────────────────────────

  Future<void> _showAddDialog() async {
    // Always re-read from SharedPreferences at dialog-open time.
    // This guarantees staff_id and staff_name are never empty even if
    // _loadStaffData() hasn't resolved yet or widget.employee is incomplete.
    final auth = await _apiService.getAuthContext();
    final staffId =
        auth['employee_id']?.isNotEmpty == true
            ? auth['employee_id']!
            : _staffId;
    final staffName =
        auth['employee_name']?.isNotEmpty == true
            ? auth['employee_name']!
            : _staffName;

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => _AddCommercialDialog(
            fetchUsers: _fetchUsers,
            currentDate: _formattedDate,
            currentNoon: _selectedNoon,
            staffId: staffId,
            staffName: staffName,
            slots: _slots,
            slotsLoading: _slotsLoading,
            initialSlot: _selectedSlot,
            onAdded: () {
              _currentPage = 1;
              _loadCommercials();
            },
            addCommercial: _addCommercial,
          ),
    );
  }

  // ─── build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildDateSelector(),
            _buildSearchField(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  // ─── AppBar ─────────────────────────────────────────────────────────────────

  Widget _buildAppBar() {
    final hasPrev = _pagination.hasPrev;
    final hasNext = _pagination.hasNext;
    final totalPages = _pagination.totalPages;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _kWhite,
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        children: [
          // Back
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Icon(Icons.arrow_back_rounded, color: _kInk, size: 26),
          ),
          const SizedBox(width: 10),
          // Title
          const Expanded(
            child: Text(
              'Commercial',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _kInk,
              ),
            ),
          ),
          // Pagination (page N/M with prev/next) — same pattern as Packing
          if (totalPages > 1) ...[
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_left_rounded,
                size: 24,
                color: hasPrev ? _kAccent : _kBorder,
              ),
              onPressed: hasPrev && !_isLoading ? _prevPage : null,
            ),
            Text(
              '${_pagination.currentPage}/$totalPages',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_right_rounded,
                size: 24,
                color: hasNext ? _kAccent : _kBorder,
              ),
              onPressed: hasNext && !_isLoading ? _nextPage : null,
            ),
            const SizedBox(width: 6),
          ],
          // Add button
          GestureDetector(
            onTap: _showAddDialog,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: _kAccent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 16, color: _kWhite),
                  SizedBox(width: 5),
                  Text(
                    'Add',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _kWhite,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Date / Session selector ─────────────────────────────────────────────────

  Widget _buildDateSelector() {
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final selectedOnly = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    final canGoNext = selectedOnly.isBefore(todayOnly);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      color: _kWhite,
      child: Row(
        children: [
          // ── Date with chevrons ──────────────────────────────────────────────
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: _kBorder),
                borderRadius: BorderRadius.circular(10),
                color: _kBg,
              ),
              child: Row(
                children: [
                  // ← prev day
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _prevDate();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        size: 20,
                        color: _kAccent,
                      ),
                    ),
                  ),
                  // Centre: calendar icon + date label (tappable → picker)
                  Expanded(
                    child: GestureDetector(
                      onTap: _pickDate,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.calendar_today_rounded,
                            size: 15,
                            color: _kAccent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _displayDate,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _kInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // → next day
                  GestureDetector(
                    onTap:
                        canGoNext
                            ? () {
                              HapticFeedback.selectionClick();
                              _nextDate();
                            }
                            : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: canGoNext ? _kAccent : _kBorder,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          // ── Slot dropdown (replaces the old AM/PM toggle) — same
          // PopupMenuButton pattern + get_slots API/model as PackingScreen. ──
          Expanded(
            child: SizedBox(
              height: 44,
              child: PopupMenuButton<String>(
                enabled: !_slotsLoading,
                onSelected: _onSlotChanged,
                offset: const Offset(0, 44),
                color: _kWhite,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: _kBorder),
                ),
                itemBuilder: (ctx) {
                  return [
                    PopupMenuItem<String>(
                      value: '',
                      child: Text(
                        'All Slots',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              _selectedSlotId.isEmpty
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                          color: _selectedSlotId.isEmpty ? _kAccent : _kInk,
                        ),
                      ),
                    ),
                    for (final s in _slots)
                      PopupMenuItem<String>(
                        value: s.slotId,
                        child: Text(
                          '${s.slotName} (${s.startTimeFormatted} – ${s.endTimeFormatted})',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                _selectedSlotId == s.slotId
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                            color:
                                _selectedSlotId == s.slotId ? _kAccent : _kInk,
                          ),
                        ),
                      ),
                  ];
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border.all(color: _kBorder),
                    borderRadius: BorderRadius.circular(10),
                    color: _kBg,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _slotsLoading
                          ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: _kAccent,
                            ),
                          )
                          : const Icon(
                            Icons.schedule_rounded,
                            size: 15,
                            color: _kAccent,
                          ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _selectedSlotLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _kInk,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.expand_more_rounded,
                        size: 16,
                        color: _kSubtext,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String get _selectedSlotLabel {
    if (_selectedSlotId.isEmpty) return 'All Slots';
    final match = _slots.where((s) => s.slotId == _selectedSlotId);
    return match.isNotEmpty ? match.first.slotName : 'All Slots';
  }

  // ─── Search field (debounced, same pattern as PackingScreen) ─────────────
  Widget _buildSearchField() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      color: _kWhite,
      child: TextField(
        controller: _searchCtrl,
        onChanged: _onSearchChanged,
        style: const TextStyle(fontSize: 13, color: _kInk),
        decoration: InputDecoration(
          hintText: 'Search user or product...',
          hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
          prefixIcon: const Icon(
            Icons.search_rounded,
            size: 18,
            color: _kSubtext,
          ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          filled: true,
          fillColor: _kBg,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kAccent, width: 1.5),
          ),
        ),
      ),
    );
  }

  // ─── Body ────────────────────────────────────────────────────────────────────

  Widget _buildBody() {
    if (_isLoading) return _buildShimmer();
    if (_errorMessage.isNotEmpty) return _buildError();
    if (_bills.isEmpty) return _buildEmpty();
    return _buildList();
  }

  Widget _buildList() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _bills.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) => _CommercialCard(bill: _bills[i]),
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => _ShimmerCard(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: _kDanger),
            const SizedBox(height: 12),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _kSubtext),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadCommercials,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kAccent,
                foregroundColor: _kWhite,
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.receipt_long_rounded, size: 56, color: _kSubtext),
          SizedBox(height: 12),
          Text(
            'No commercial bills found',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _kSubtext,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Tap + Add to create a new commercial entry.',
            style: TextStyle(fontSize: 12, color: _kSubtext),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// COMMERCIAL CARD
// ─────────────────────────────────────────────────────────────────────────────

class _CommercialCard extends StatelessWidget {
  final CommercialBill bill;
  const _CommercialCard({required this.bill});

  @override
  Widget build(BuildContext context) {
    final userIdShort =
        bill.userId.contains('_')
            ? bill.userId.substring(bill.userId.lastIndexOf('_') + 1)
            : bill.userId;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top row: user + product badge ──────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bill.userName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _kInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ID: $userIdShort',
                      style: const TextStyle(fontSize: 11, color: _kSubtext),
                    ),
                  ],
                ),
              ),
              _ProductBadge(name: bill.productName),
            ],
          ),
          const SizedBox(height: 12),
          // ── Metrics row ────────────────────────────────────────────────────
          Row(
            children: [
              _MetricCell(
                label: 'Qty',
                value: '${_fmt(bill.qty)} ${bill.unitName}',
                accent: _kAccent,
              ),
              const SizedBox(width: 12),
              _MetricCell(
                label: 'Rate',
                value: '₹${_fmt(bill.rate)}',
                accent: _kWarning,
              ),
              const SizedBox(width: 12),
              _MetricCell(
                label: 'Price',
                value: '₹${_fmt(bill.price)}',
                accent: _kSuccess,
                bold: true,
              ),
            ],
          ),
          if (bill.createdAt.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(color: _kBorder, height: 1),
            const SizedBox(height: 8),
            Text(
              bill.createdAt,
              style: const TextStyle(fontSize: 10, color: _kSubtext),
            ),
          ],
        ],
      ),
    );
  }

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}

class _ProductBadge extends StatelessWidget {
  final String name;
  const _ProductBadge({required this.name});

  @override
  Widget build(BuildContext context) {
    final isBuffalo = name.toLowerCase().contains('buffalo');
    final color = isBuffalo ? _kWarning : _kAccent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        name,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  final bool bold;
  const _MetricCell({
    required this.label,
    required this.value,
    required this.accent,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: accent.withOpacity(0.07),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: accent.withOpacity(0.8),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: _kInk,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ADD COMMERCIAL DIALOG
// ─────────────────────────────────────────────────────────────────────────────

class _AddCommercialDialog extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> Function() fetchUsers;
  final String currentDate;
  final String currentNoon;
  final String staffId;
  final String staffName;
  // Slots for the required slot dropdown — same list/model as the screen's
  // filter (loaded once via get_slots), plus whichever slot was selected in
  // the filter bar so the dialog can default to it.
  final List<Slot> slots;
  final bool slotsLoading;
  final Slot? initialSlot;
  final VoidCallback onAdded;
  final Future<void> Function(Map<String, dynamic>) addCommercial;

  const _AddCommercialDialog({
    required this.fetchUsers,
    required this.currentDate,
    required this.currentNoon,
    required this.staffId,
    required this.staffName,
    required this.slots,
    required this.slotsLoading,
    this.initialSlot,
    required this.onAdded,
    required this.addCommercial,
  });

  @override
  State<_AddCommercialDialog> createState() => _AddCommercialDialogState();
}

class _AddCommercialDialogState extends State<_AddCommercialDialog> {
  // Users
  List<Map<String, dynamic>> _users = [];
  bool _loadingUsers = true;

  // Selected values
  Map<String, dynamic>? _selectedUser;
  _Product? _selectedProduct;
  Slot? _selectedSlot;

  // Controllers
  final _qtyCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  bool _isSaving = false;
  String? _saveError;

  // Filtered user list for autocomplete
  List<Map<String, dynamic>> _filteredUsers = [];
  bool _showDropdown = false;
  final _userFieldFocus = FocusNode();
  final _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;

  @override
  void initState() {
    super.initState();
    _selectedSlot = widget.initialSlot;
    _loadUsers();
    _qtyCtrl.addListener(_computePrice);
    _rateCtrl.addListener(_computePrice);
  }

  @override
  void dispose() {
    _removeOverlay();
    _qtyCtrl.dispose();
    _rateCtrl.dispose();
    _priceCtrl.dispose();
    _searchCtrl.dispose();
    _userFieldFocus.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    final users = await widget.fetchUsers();
    if (!mounted) return;
    setState(() {
      _users = users;
      _filteredUsers = users;
      _loadingUsers = false;
    });
  }

  void _filterUsers(String query) {
    final q = query.toLowerCase();
    setState(() {
      _filteredUsers =
          _users.where((u) {
            final name =
                (u['user_name'] ?? u['first_name'] ?? u['username'] ?? '')
                    .toString()
                    .toLowerCase();
            final id = (u['user_id'] ?? '').toString().toLowerCase();
            return name.contains(q) || id.contains(q);
          }).toList();
    });
    _updateOverlay();
  }

  void _computePrice() {
    final qty = double.tryParse(_qtyCtrl.text) ?? 0;
    final rate = double.tryParse(_rateCtrl.text) ?? 0;
    final price = qty * rate;
    _priceCtrl.text = price > 0 ? price.toStringAsFixed(2) : '';
  }

  void _onUserSearchChanged(String val) {
    _filterUsers(val);
    if (!_showDropdown) {
      setState(() => _showDropdown = true);
      _showOverlay();
    } else {
      _updateOverlay();
    }
  }

  void _selectUser(Map<String, dynamic> user) {
    setState(() {
      _selectedUser = user;
      _searchCtrl.text =
          (user['user_name'] ?? user['first_name'] ?? user['username'] ?? '')
              .toString();
      _showDropdown = false;
    });
    _removeOverlay();
    _userFieldFocus.unfocus();
  }

  void _showOverlay() {
    _overlayEntry = OverlayEntry(
      builder:
          (_) => _UserDropdown(
            link: _layerLink,
            users: _filteredUsers,
            loading: _loadingUsers,
            onSelect: _selectUser,
          ),
    );
    Overlay.of(context).insert(_overlayEntry!);
  }

  void _updateOverlay() {
    _overlayEntry?.markNeedsBuild();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  Future<void> _submit() async {
    // Validation
    if (_selectedUser == null) {
      setState(() => _saveError = 'Please select a user.');
      return;
    }
    if (_selectedProduct == null) {
      setState(() => _saveError = 'Please select a product.');
      return;
    }
    if (_qtyCtrl.text.trim().isEmpty) {
      setState(() => _saveError = 'Please enter quantity.');
      return;
    }
    if (_rateCtrl.text.trim().isEmpty) {
      setState(() => _saveError = 'Please enter rate.');
      return;
    }
    if (_selectedSlot == null) {
      setState(() => _saveError = 'Please select a slot.');
      return;
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    try {
      final now = DateTime.now();
      final billDate =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final billNoon = now.hour < 12 ? 'AM' : 'PM';

      final userId =
          (_selectedUser!['user_id'] ?? _selectedUser!['id'] ?? '').toString();
      final userName =
          (_selectedUser!['user_name'] ??
                  _selectedUser!['first_name'] ??
                  _selectedUser!['username'] ??
                  '')
              .toString();

      final payload = {
        'user_id': userId,
        'user_name': userName,
        'product_category_id': 'PCID_00001',
        'product_category_name': 'Milk',
        'product_id': _selectedProduct!.productId,
        'product_name': _selectedProduct!.productName,
        'unit_id': _selectedProduct!.unitId,
        'unit_name': _selectedProduct!.unitName,
        'qs_product_id': _selectedProduct!.qsProductId,
        'qs_product_name': _selectedProduct!.qsProductName,
        'qty': _qtyCtrl.text.trim(),
        'rate': _rateCtrl.text.trim(),
        'price': _priceCtrl.text.trim(),
        'type': 'commercial',
        'bill_date': billDate,
        'bill_noon': billNoon,
        'staff_id': widget.staffId,
        'staff_name': widget.staffName,
        'slot_id': _selectedSlot!.slotId,
        'slot_name': _selectedSlot!.slotName,
      };

      await widget.addCommercial(payload);

      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onAdded();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Commercial Added Successfully!'),
          backgroundColor: _kSuccess,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _kWhite,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ─────────────────────────────────────────────────────
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _kAccentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.add_shopping_cart_rounded,
                      size: 18,
                      color: _kAccent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Add Commercial',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _kInk,
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      _removeOverlay();
                      Navigator.of(context).pop();
                    },
                    child: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: _kSubtext,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ── Scrollable form ───────────────────────────────────────────
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. User field
                      _fieldLabel('User'),
                      const SizedBox(height: 6),
                      CompositedTransformTarget(
                        link: _layerLink,
                        child: TextField(
                          controller: _searchCtrl,
                          focusNode: _userFieldFocus,
                          onChanged: _onUserSearchChanged,
                          onTap: () {
                            if (!_showDropdown) {
                              setState(() => _showDropdown = true);
                              _showOverlay();
                            }
                          },
                          decoration: _inputDecoration(
                            hint: 'Search user...',
                            suffix:
                                _loadingUsers
                                    ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.5,
                                        color: _kAccent,
                                      ),
                                    )
                                    : Icon(
                                      _showDropdown
                                          ? Icons.keyboard_arrow_up_rounded
                                          : Icons.keyboard_arrow_down_rounded,
                                      color: _kSubtext,
                                    ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 2. Product field
                      _fieldLabel('Product'),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<_Product>(
                        value: _selectedProduct,
                        decoration: _inputDecoration(hint: 'Select product'),
                        isExpanded: true,
                        items:
                            _kProducts
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p,
                                    child: Text(
                                      p.productName,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) => setState(() => _selectedProduct = v),
                        style: const TextStyle(fontSize: 14, color: _kInk),
                        dropdownColor: _kWhite,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      const SizedBox(height: 14),

                      // 2b. Slot field — same get_slots list as the screen's
                      // filter bar, required so the bill is tagged with a slot.
                      _fieldLabel('Slot'),
                      const SizedBox(height: 6),
                      widget.slotsLoading
                          ? const SizedBox(
                            height: 44,
                            child: Center(
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                  color: _kAccent,
                                ),
                              ),
                            ),
                          )
                          : DropdownButtonFormField<Slot>(
                            value: _selectedSlot,
                            decoration: _inputDecoration(hint: 'Select slot'),
                            isExpanded: true,
                            items:
                                widget.slots
                                    .map(
                                      (s) => DropdownMenuItem(
                                        value: s,
                                        child: Text(
                                          '${s.slotName} (${s.startTimeFormatted} – ${s.endTimeFormatted})',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (v) => setState(() => _selectedSlot = v),
                            style: const TextStyle(fontSize: 14, color: _kInk),
                            dropdownColor: _kWhite,
                            borderRadius: BorderRadius.circular(12),
                          ),
                      const SizedBox(height: 14),

                      // 3. Qty + Rate + Price
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _fieldLabel('Qty'),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: _qtyCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'^\d+\.?\d{0,3}'),
                                    ),
                                  ],
                                  decoration: _inputDecoration(hint: '0.00'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _fieldLabel('Rate (₹)'),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: _rateCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'^\d+\.?\d{0,2}'),
                                    ),
                                  ],
                                  decoration: _inputDecoration(hint: '0.00'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _fieldLabel('Price (₹) — auto-calculated'),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _priceCtrl,
                        readOnly: true,
                        decoration: _inputDecoration(
                          hint: '0.00',
                        ).copyWith(filled: true, fillColor: _kBg),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _kSuccess,
                        ),
                      ),

                      // ── Error ─────────────────────────────────────────────────
                      if (_saveError != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _kDanger.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _kDanger.withOpacity(0.3),
                            ),
                          ),
                          child: Text(
                            _saveError!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _kDanger,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // ── Save button ─────────────────────────────────────────────────
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kAccent,
                    foregroundColor: _kWhite,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child:
                      _isSaving
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _kWhite,
                            ),
                          )
                          : const Text(
                            'Add Commercial',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fieldLabel(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: _kSubtext,
    ),
  );

  InputDecoration _inputDecoration({
    String hint = '',
    Widget? suffix,
  }) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 14, color: _kSubtext),
    suffixIcon:
        suffix != null
            ? Padding(padding: const EdgeInsets.only(right: 10), child: suffix)
            : null,
    suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
    filled: false,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _kBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _kBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _kAccent, width: 1.5),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// USER DROPDOWN OVERLAY
// ─────────────────────────────────────────────────────────────────────────────

class _UserDropdown extends StatelessWidget {
  final LayerLink link;
  final List<Map<String, dynamic>> users;
  final bool loading;
  final void Function(Map<String, dynamic>) onSelect;

  const _UserDropdown({
    required this.link,
    required this.users,
    required this.loading,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      width: 300,
      child: CompositedTransformFollower(
        link: link,
        showWhenUnlinked: false,
        offset: const Offset(0, 50),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(12),
          color: _kWhite,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child:
                loading
                    ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _kAccent,
                        ),
                      ),
                    )
                    : users.isEmpty
                    ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'No users found',
                        style: TextStyle(fontSize: 13, color: _kSubtext),
                      ),
                    )
                    : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: users.length,
                      itemBuilder: (_, i) {
                        final u = users[i];
                        final name =
                            (u['user_name'] ??
                                    u['first_name'] ??
                                    u['username'] ??
                                    '')
                                .toString();
                        final id = (u['user_id'] ?? '').toString();
                        return InkWell(
                          onTap: () => onSelect(u),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: _kAccentSoft,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: Text(
                                      name.isNotEmpty
                                          ? name[0].toUpperCase()
                                          : '?',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: _kAccent,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: _kInk,
                                        ),
                                      ),
                                      Text(
                                        id,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: _kSubtext,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER CARD (loading placeholder)
// ─────────────────────────────────────────────────────────────────────────────

class _ShimmerCard extends StatefulWidget {
  @override
  State<_ShimmerCard> createState() => _ShimmerCardState();
}

class _ShimmerCardState extends State<_ShimmerCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _anim = Tween(begin: 0.4, end: 0.9).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder:
          (_, __) => Opacity(
            opacity: _anim.value,
            child: Container(
              height: 122,
              decoration: BoxDecoration(
                color: _kWhite,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _kBorder),
              ),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(width: 140, height: 14, color: _kBorder),
                      const Spacer(),
                      Container(width: 70, height: 20, color: _kBorder),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(width: 80, height: 11, color: _kBorder),
                  const SizedBox(height: 14),
                  Row(
                    children: List.generate(
                      3,
                      (i) => Expanded(
                        child: Container(
                          height: 36,
                          margin: EdgeInsets.only(right: i < 2 ? 10 : 0),
                          decoration: BoxDecoration(
                            color: _kBorder,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }
}
