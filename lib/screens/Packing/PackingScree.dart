// lib/screens/Packing/PackingScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// PACKING SCREEN
//
// APIs used:
//   • get_packing_history       → paginated packing list (20/page)
//   • PackingImageUpload.php    → multipart image upload (with ImageResizer logic)
//   • update_packing_image_name → save uploaded image name to DB
//   • update_packing_qty        → save packed quantity to DB
//
// Features:
//   • Date picker + AM/PM session toggle (auto-defaults to current session)
//   • Real-time search with 500ms debounce → triggers backend search + resets page
//   • Packed / Unpacked filter chip
//   • Paginated card list (prev / next)
//   • "Pack Now" bottom sheet: qty input + image picker with compress/resize
//   • Image thumbnail viewer (full-screen dialog)
//   • Status badge (Packed ✓ / Pending ⏳)
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import '../../services/image_processor.dart';

// ─── Design tokens (matches OperationsDepartmentScreen palette) ──────────────
const Color _kBg = Color(0xFFF2F4FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kPrimary = Color(0xFF6366F1); // indigo-500
const Color _kSuccess = Color(0xFF10B981); // emerald-500
const Color _kWarning = Color(0xFFF59E0B); // amber-500
const Color _kDanger = Color(0xFFEF4444); // red-500
const Color _kInfo = Color(0xFF3B82F6); // blue-500

// Packing image upload endpoint
const String _kPackingImageUploadUrl =
    'https://ni.nativer.in/ac/gamma/crista/api/Packing/PackingImageUpload.php';

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class PackingEntry {
  final String changeLogId;
  final String userId;
  final String userName;
  final String productCategoryId;
  final String productCategoryName;
  final String productId;
  final String productName;
  final String unitId;
  final String unitName;
  final String qsProductId;
  final String qsProductName;
  final double requestedQty;
  final double packedQty;
  final String modifyDate;
  final String modifyNoon;
  final String status;
  final String addedStaffId;
  final String addedStaffName;
  final String packedStaffId;
  final String packedStaffName;
  final String approvedStaffId;
  final String approvedStaffName;
  final String packedImageName;
  final String createdAt;
  final String updatedAt;
  final bool isApproved;
  final bool packed;
  final String type;
  final double qsQty;
  final String qsUnit;
  final double? maxWeightLimit;
  final double? comboProductQty;
  final String? comboUnit;

  const PackingEntry({
    required this.changeLogId,
    required this.userId,
    required this.userName,
    required this.productCategoryId,
    required this.productCategoryName,
    required this.productId,
    required this.productName,
    required this.unitId,
    required this.unitName,
    required this.qsProductId,
    required this.qsProductName,
    required this.requestedQty,
    required this.packedQty,
    required this.modifyDate,
    required this.modifyNoon,
    required this.status,
    required this.addedStaffId,
    required this.addedStaffName,
    required this.packedStaffId,
    required this.packedStaffName,
    required this.approvedStaffId,
    required this.approvedStaffName,
    required this.packedImageName,
    required this.createdAt,
    required this.updatedAt,
    required this.isApproved,
    required this.packed,
    required this.type,
    required this.qsQty,
    required this.qsUnit,
    this.maxWeightLimit,
    this.comboProductQty,
    this.comboUnit,
  });

  factory PackingEntry.fromJson(Map<String, dynamic> j) {
    final qsQty = double.tryParse(j['qs_qty']?.toString() ?? '1') ?? 1.0;
    return PackingEntry(
      changeLogId: j['change_log_id']?.toString() ?? '',
      userId: j['user_id']?.toString() ?? '',
      userName: j['user_name']?.toString() ?? '',
      productCategoryId: j['product_category_id']?.toString() ?? '',
      productCategoryName: j['product_category_name']?.toString() ?? '',
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unitName: j['unit_name']?.toString() ?? '',
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      requestedQty: double.tryParse(j['requested_qty']?.toString() ?? '0') ?? 0,
      packedQty: double.tryParse(j['packed_qty']?.toString() ?? '0') ?? 0,
      modifyDate: j['modify_date']?.toString() ?? '',
      modifyNoon: j['modify_noon']?.toString() ?? '',
      status: j['status']?.toString() ?? '',
      addedStaffId: j['added_staff_id']?.toString() ?? '',
      addedStaffName: j['added_staff_name']?.toString() ?? '',
      packedStaffId: j['packed_staff_id']?.toString() ?? '',
      packedStaffName: j['packed_staff_name']?.toString() ?? '',
      approvedStaffId: j['approved_staff_id']?.toString() ?? '',
      approvedStaffName: j['approved_staff_name']?.toString() ?? '',
      packedImageName: j['packed_image_name']?.toString() ?? '',
      createdAt: j['created_at']?.toString() ?? '',
      updatedAt: j['updated_at']?.toString() ?? '',
      isApproved: (j['is_approved']?.toString() ?? '0') == '1',
      packed: (j['packed']?.toString() ?? '0') == '1',
      type: j['type']?.toString() ?? 'Regular',
      qsQty: qsQty,
      qsUnit: j['qs_unit']?.toString() ?? j['unit_name']?.toString() ?? '',
      maxWeightLimit: double.tryParse(j['max_weight_limit']?.toString() ?? ''),
      comboProductQty: double.tryParse(
        j['combo_product_qty']?.toString() ?? '',
      ),
      comboUnit: j['combo_unit']?.toString(),
    );
  }

  /// Display quantity = stored qty × qs_qty
  double get displayRequestedQty => requestedQty * qsQty;
  double get displayPackedQty => packedQty * qsQty;

  bool get isCombo => type == 'Combo_Product';
}

class _Pagination {
  final int totalRecords;
  final int totalPages;
  final int currentPage;
  final int perPage;
  final bool hasNext;
  final bool hasPrev;

  const _Pagination({
    required this.totalRecords,
    required this.totalPages,
    required this.currentPage,
    required this.perPage,
    required this.hasNext,
    required this.hasPrev,
  });

  factory _Pagination.fromJson(Map<String, dynamic> j) => _Pagination(
    totalRecords: int.tryParse(j['total_records']?.toString() ?? '0') ?? 0,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
    currentPage: int.tryParse(j['current_page']?.toString() ?? '1') ?? 1,
    perPage: int.tryParse(j['per_page']?.toString() ?? '20') ?? 20,
    hasNext: j['has_next'] == true || j['has_next'] == 'true',
    hasPrev: j['has_prev'] == true || j['has_prev'] == 'true',
  );

  static _Pagination empty() => const _Pagination(
    totalRecords: 0,
    totalPages: 1,
    currentPage: 1,
    perPage: 20,
    hasNext: false,
    hasPrev: false,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class PackingScreen extends StatefulWidget {
  const PackingScreen({super.key});
  @override
  State<PackingScreen> createState() => _PackingScreenState();
}

class _PackingScreenState extends State<PackingScreen> {
  final _api = ApiService();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  Timer? _debounce;

  // Filter state
  DateTime _selectedDate = DateTime.now();
  String _session = DateTime.now().hour < 12 ? 'AM' : 'PM'; // default
  String _packedFilter = 'all'; // all | packed | unpacked

  // Data
  List<PackingEntry> _entries = [];
  _Pagination _pagination = _Pagination.empty();
  bool _loading = false;
  bool _isRefresh = false;
  String? _error;

  // Pagination
  int _currentPage = 1;
  static const int _perPage = 20;

  // Employee context
  String _employeeId = '';
  String _employeeName = '';

  @override
  void initState() {
    super.initState();
    _loadEmployeeProfile();
    _fetchEntries();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ── Employee profile ────────────────────────────────────────────────────────
  Future<void> _loadEmployeeProfile() async {
    try {
      final profile = await _api.getEmployeeProfile();
      _employeeId = profile['employee_id'] ?? '';
      _employeeName = profile['name'] ?? '';
    } catch (_) {}
  }

  // ── Fetch packing history ───────────────────────────────────────────────────
  Future<void> _fetchEntries({bool silent = false}) async {
    if (!mounted) return;
    setState(() {
      if (silent) {
        _isRefresh = true;
      } else {
        _loading = true;
      }
      _error = null;
    });

    try {
      final dateStr =
          '${_selectedDate.year.toString().padLeft(4, '0')}'
          '-${_selectedDate.month.toString().padLeft(2, '0')}'
          '-${_selectedDate.day.toString().padLeft(2, '0')}';

      final vcon = <String, dynamic>{
        'packing_date': dateStr,
        'packing_noon': _session,
        'page': _currentPage,
        'per_page': _perPage,
      };

      final search = _searchCtrl.text.trim();
      if (search.isNotEmpty) vcon['search'] = search;

      if (_packedFilter != 'all') vcon['packed_filter'] = _packedFilter;

      // FIX: callApi throws Exception for error:true responses (including
      // "no records found"). Catch those and show _EmptyState, not _ErrorState.
      Map<String, dynamic> data;
      try {
        data = await _api.callApi(
          requestTag: 'get_packing_history',
          vcon: vcon,
          requireAuth: true,
        );
      } on Exception catch (e) {
        final msg = e.toString().toLowerCase();
        if (msg.contains('no record') ||
            msg.contains('not found') ||
            msg.contains('no data') ||
            msg.contains('empty') ||
            msg.contains('no packing')) {
          if (mounted)
            setState(() {
              _entries = [];
              _pagination = _Pagination.empty();
              _loading = false;
              _isRefresh = false;
            });
          return;
        }
        rethrow;
      }

      // Support both response shapes:
      //   { "content": { "packing_history": [...], "pagination": {...} } }
      //   { "content": { "data": [...], "pagination": {...} } }
      final contentMap = data['content'] as Map<String, dynamic>? ?? {};
      final rawList =
          (contentMap['packing_history'] ??
                  contentMap['data'] ??
                  contentMap['records'] ??
                  [])
              as List? ??
          [];

      final list =
          rawList
              .whereType<Map<String, dynamic>>()
              .map(PackingEntry.fromJson)
              .toList();

      final pag =
          contentMap['pagination'] != null
              ? _Pagination.fromJson(
                contentMap['pagination'] as Map<String, dynamic>,
              )
              : _Pagination.empty();

      if (mounted)
        setState(() {
          _entries = list;
          _pagination = pag;
          _loading = false;
          _isRefresh = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
          _isRefresh = false;
        });
    }
  }

  // ── Search debounce ─────────────────────────────────────────────────────────
  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _currentPage = 1;
      _fetchEntries();
    });
  }

  // ── Pagination controls ─────────────────────────────────────────────────────
  void _prevPage() {
    if (_pagination.hasPrev) {
      _currentPage--;
      _fetchEntries();
      if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    }
  }

  void _nextPage() {
    if (_pagination.hasNext) {
      _currentPage++;
      _fetchEntries();
      if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    }
  }

  // ── Date picker ─────────────────────────────────────────────────────────────
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _kPrimary),
            ),
            child: child!,
          ),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _currentPage = 1;
      });
      _fetchEntries();
    }
  }

  // ── View image full screen ──────────────────────────────────────────────────
  void _viewImage(PackingEntry entry) {
    showDialog(
      context: context,
      builder: (_) => _ImageViewerDialog(imageName: entry.packedImageName),
    );
  }

  // ── Details dialog ──────────────────────────────────────────────────────────
  void _viewDetails(PackingEntry entry) {
    showDialog(
      context: context,
      builder: (_) => _DetailsDialog(entry: entry, onViewImage: _viewImage),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _FilterBar(
            selectedDate: _selectedDate,
            session: _session,
            packedFilter: _packedFilter,
            searchCtrl: _searchCtrl,
            onPickDate: _pickDate,
            onSessionChange: (v) {
              setState(() {
                _session = v;
                _currentPage = 1;
              });
              _fetchEntries();
            },
            onFilterChange: (v) {
              setState(() {
                _packedFilter = v;
                _currentPage = 1;
              });
              _fetchEntries();
            },
            onSearchChanged: _onSearchChanged,
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  AppBar _buildAppBar() {
    final hasPrev = _pagination.hasPrev;
    final hasNext = _pagination.hasNext;
    final totalPages = _pagination.totalPages;

    return AppBar(
      backgroundColor: _kWhite,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
        onPressed: () => Navigator.pop(context),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.inventory_2_rounded,
              size: 18,
              color: _kWhite,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Packing',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: _kInk,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
      actions: [
        if (_isRefresh)
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _kPrimary,
                ),
              ),
            ),
          ),
        if (totalPages > 1) ...[
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32),
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 30,
              color: hasPrev ? _kPrimary : _kSubtext,
            ),
            onPressed: hasPrev && !_loading ? _prevPage : null,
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
              size: 30,
              color: hasNext ? _kPrimary : _kSubtext,
            ),
            onPressed: hasNext && !_loading ? _nextPage : null,
          ),
          const SizedBox(width: 4),
        ],
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _kBorder),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_error != null) {
      return _ErrorState(message: _error!, onRetry: _fetchEntries);
    }
    if (_entries.isEmpty) {
      return const _EmptyState();
    }
    return ListView.separated(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      itemCount: _entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder:
          (_, i) => _PackingCard(
            entry: _entries[i],
            onDetails: _viewDetails,
            onViewImage: _viewImage,
            api: _api,
            employeeId: _employeeId,
            employeeName: _employeeName,
            onSaved: () => _fetchEntries(silent: true),
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER BAR
// ─────────────────────────────────────────────────────────────────────────────

class _FilterBar extends StatelessWidget {
  final DateTime selectedDate;
  final String session;
  final String packedFilter;
  final TextEditingController searchCtrl;
  final VoidCallback onPickDate;
  final ValueChanged<String> onSessionChange;
  final ValueChanged<String> onFilterChange;
  final ValueChanged<String> onSearchChanged;

  const _FilterBar({
    required this.selectedDate,
    required this.session,
    required this.packedFilter,
    required this.searchCtrl,
    required this.onPickDate,
    required this.onSessionChange,
    required this.onFilterChange,
    required this.onSearchChanged,
  });

  String get _dateLabel {
    final months = [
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
    return '${selectedDate.day} ${months[selectedDate.month - 1]} ${selectedDate.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Date + Session
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: onPickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: _kBorder),
                      borderRadius: BorderRadius.circular(10),
                      color: _kBg,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_today_rounded,
                          size: 15,
                          color: _kPrimary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _dateLabel,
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
              ),
              const SizedBox(width: 8),
              // AM / PM toggle
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: _kBorder),
                  borderRadius: BorderRadius.circular(10),
                  color: _kBg,
                ),
                child: Row(
                  children:
                      ['AM', 'PM']
                          .map(
                            (s) => GestureDetector(
                              onTap: () => onSessionChange(s),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      session == s
                                          ? _kPrimary
                                          : Colors.transparent,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Text(
                                  s,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: session == s ? _kWhite : _kSubtext,
                                  ),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Row 2: Search
          TextField(
            controller: searchCtrl,
            onChanged: onSearchChanged,
            style: const TextStyle(fontSize: 13, color: _kInk),
            decoration: InputDecoration(
              hintText: 'Search by customer or product…',
              hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 18,
                color: _kSubtext,
              ),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: searchCtrl,
                builder:
                    (_, val, __) =>
                        val.text.isNotEmpty
                            ? GestureDetector(
                              onTap: () {
                                searchCtrl.clear();
                                onSearchChanged('');
                              },
                              child: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _kSubtext,
                              ),
                            )
                            : const SizedBox.shrink(),
              ),
              filled: true,
              fillColor: _kBg,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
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
                borderSide: const BorderSide(color: _kPrimary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Row 3: Packed filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChip(
                  label: 'All',
                  value: 'all',
                  selected: packedFilter == 'all',
                  onTap: onFilterChange,
                ),
                const SizedBox(width: 6),
                _FilterChip(
                  label: 'Unpacked',
                  value: 'unpacked',
                  selected: packedFilter == 'unpacked',
                  onTap: onFilterChange,
                  color: _kWarning,
                ),
                const SizedBox(width: 6),
                _FilterChip(
                  label: 'Packed',
                  value: 'packed',
                  selected: packedFilter == 'packed',
                  onTap: onFilterChange,
                  color: _kSuccess,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final String value;
  final bool selected;
  final ValueChanged<String> onTap;
  final Color color;

  const _FilterChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
    this.color = _kPrimary,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onTap(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : _kBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? color : _kBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? color : _kSubtext,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PACKING CARD
// Packed   → header + customer + id + product/reqQty + packedQty + thumbnail
// Unpacked → header + customer + id + product/reqQty + qty input + cam + save
// Tapping the card (anywhere) opens the details dialog.
// ─────────────────────────────────────────────────────────────────────────────

class _PackingCard extends StatefulWidget {
  final PackingEntry entry;
  final ValueChanged<PackingEntry> onDetails;
  final ValueChanged<PackingEntry> onViewImage;
  // callbacks needed by the unpacked inline section
  final ApiService api;
  final String employeeId;
  final String employeeName;
  final VoidCallback onSaved;

  const _PackingCard({
    required this.entry,
    required this.onDetails,
    required this.onViewImage,
    required this.api,
    required this.employeeId,
    required this.employeeName,
    required this.onSaved,
  });

  @override
  State<_PackingCard> createState() => _PackingCardState();
}

class _PackingCardState extends State<_PackingCard> {
  // Unpacked-only state
  late final TextEditingController _qtyCtrl;
  File? _imageFile;
  String? _imageError;
  String? _qtyError;
  bool _saving = false;
  String? _statusMsg;
  bool _statusIsError = false;

  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _qtyCtrl = TextEditingController(
      text: e.displayRequestedQty.toStringAsFixed(3),
    );
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    super.dispose();
  }

  bool get _isPastDate {
    final today = DateTime.now();
    final todayStr =
        '${today.year.toString().padLeft(4, '0')}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    return widget.entry.modifyDate.compareTo(todayStr) < 0;
  }

  // ── Image pick ──────────────────────────────────────────────────────────────
  // Pick at full quality — ImageProcessor.smartProcess() handles
  // resize (>1080px), JPEG conversion, badge stamping, and quality (70).
  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source);
      if (picked == null) return;
      setState(() {
        _imageFile = File(picked.path);
        _imageError = null;
      });
    } catch (e) {
      setState(() => _imageError = 'Failed to pick image');
    }
  }

  void _showImageSource() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _kWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (_) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Select Image Source',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _SourceBtn(
                          icon: Icons.camera_alt_rounded,
                          label: 'Camera',
                          onTap: () {
                            Navigator.pop(context);
                            _pickImage(ImageSource.camera);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _SourceBtn(
                          icon: Icons.photo_library_rounded,
                          label: 'Gallery',
                          onTap: () {
                            Navigator.pop(context);
                            _pickImage(ImageSource.gallery);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
  }

  bool _validateQty() {
    final raw = _qtyCtrl.text.trim();
    final val = double.tryParse(raw);
    if (val == null || val <= 0) {
      setState(() => _qtyError = 'Enter a valid quantity');
      return false;
    }
    if (raw.contains('.') && raw.split('.').last.length > 3) {
      setState(() => _qtyError = 'Max 3 decimal places');
      return false;
    }
    setState(() => _qtyError = null);
    return true;
  }

  // ── Image upload via ImageProcessor (mirrors StockEntryScreen._uploadImage) ─
  // • Fetches GPS location
  // • Calls smartProcess: resize if >1080px, white bg, staff badge, JPEG q70
  // • Uploads processed bytes to PackingImageUpload.php
  Future<String> _uploadImage(File file) async {
    final entry = widget.entry;

    final location = await ImageProcessor.getCurrentLocation();
    final timestamp = ImageProcessor.formatTimestamp(DateTime.now());

    final result = await ImageProcessor.smartProcess(
      file: file,
      productId: entry.changeLogId, // used as prefix in the filename
      staff: StaffDetails(
        employeeId: widget.employeeId,
        employeeName: widget.employeeName,
        timestamp: timestamp,
        location: location,
      ),
    );

    debugPrint(
      '[ImageProcessor/Packing] actions=${result.actions} '
      '${result.originalSize ~/ 1024}KB → ${result.outputSize ~/ 1024}KB',
    );

    return await widget.api.uploadPackingImage(
      result.bytes,
      result.suggestedFileName,
    );
  }

  Future<void> _save() async {
    if (!_validateQty()) return;
    if (_imageFile == null) {
      setState(() => _imageError = 'Please select a packing image');
      return;
    }
    setState(() {
      _saving = true;
      _statusMsg = 'Processing image…';
      _statusIsError = false;
    });
    try {
      final entry = widget.entry;

      setState(() => _statusMsg = 'Uploading image…');
      final uploaded = await _uploadImage(_imageFile!);

      setState(() => _statusMsg = 'Saving…');
      await widget.api.callApi(
        requestTag: 'update_packing_image_name',
        vcon: {
          'change_log_id': entry.changeLogId,
          'packed_image_name': uploaded,
        },
        requireAuth: true,
      );

      final displayQty = double.parse(_qtyCtrl.text.trim());
      final storedQty = displayQty / entry.qsQty;
      await widget.api.callApi(
        requestTag: 'update_packing_qty',
        vcon: {
          'change_log_id': entry.changeLogId,
          'packed_qty': storedQty.toStringAsFixed(6),
          'packed_staff_id': widget.employeeId,
          'packed_staff_name': widget.employeeName,
        },
        requireAuth: true,
      );

      HapticFeedback.mediumImpact();
      widget.onSaved();
    } catch (e) {
      setState(() {
        _statusMsg = e.toString().replaceFirst('Exception: ', '');
        _statusIsError = true;
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final isPacked = entry.packed;
    final hasImage = entry.packedImageName.isNotEmpty;

    return GestureDetector(
      onTap: () => widget.onDetails(entry),
      child: Container(
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isPacked ? _kSuccess.withOpacity(0.3) : _kBorder,
            width: isPacked ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: (isPacked ? _kSuccess : _kWarning).withOpacity(0.07),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ───────────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _kBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(17),
                ),
                border: Border(bottom: BorderSide(color: _kBorder)),
              ),
              child: Row(
                children: [
                  Text(
                    '#${entry.changeLogId}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                  ),
                  const Spacer(),
                  _StatusBadge(packed: isPacked),
                ],
              ),
            ),

            // ── Body: left image panel + right info panel ─────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── LEFT: full-height image panel ──────────────────────────
                GestureDetector(
                  onTap: () {
                    if (isPacked && hasImage) {
                      widget.onViewImage(entry);
                    } else if (!isPacked && !_isPastDate) {
                      _showImageSource();
                    }
                  },
                  behavior: HitTestBehavior.opaque,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(17),
                    ),
                    child: SizedBox(
                      width: 110,
                      child: Stack(
                        children: [
                          // ── Background: image or placeholder ───────────────
                          Positioned.fill(
                            child:
                                (isPacked && hasImage)
                                    ? _PackingImage(
                                      imageName: entry.packedImageName,
                                      width: 110,
                                      height: 140,
                                      fit: BoxFit.cover,
                                    )
                                    : (!isPacked && _imageFile != null)
                                    ? Image.file(
                                      _imageFile!,
                                      width: 110,
                                      height: 140,
                                      fit: BoxFit.cover,
                                    )
                                    : Container(
                                      color: _kBg,
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            isPacked
                                                ? Icons
                                                    .image_not_supported_outlined
                                                : (_imageError != null
                                                    ? Icons
                                                        .error_outline_rounded
                                                    : Icons.camera_alt_rounded),
                                            size: 28,
                                            color:
                                                _imageError != null
                                                    ? _kDanger
                                                    : _kSubtext,
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            isPacked
                                                ? 'No Image'
                                                : 'Tap to add',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  _imageError != null
                                                      ? _kDanger
                                                      : _kSubtext,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                      ),
                                    ),
                          ),

                          // Tap-to-view overlay on packed image
                          if (isPacked && hasImage)
                            Positioned(
                              bottom: 6,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.zoom_in_rounded,
                                        size: 11,
                                        color: _kWhite,
                                      ),
                                      SizedBox(width: 3),
                                      Text(
                                        'View',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: _kWhite,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                          // Re-pick badge for unpacked with image already chosen
                          if (!isPacked && _imageFile != null)
                            Positioned(
                              bottom: 6,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.camera_alt_rounded,
                                        size: 11,
                                        color: _kWhite,
                                      ),
                                      SizedBox(width: 3),
                                      Text(
                                        'Change',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: _kWhite,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Divider
                Container(width: 1, color: _kBorder),

                // ── RIGHT: info + controls ──────────────────────────────────
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Customer
                        _InfoCell(label: 'Customer', value: entry.userName),
                        const SizedBox(height: 6),
                        // ID
                        _InfoCell(label: 'ID', value: entry.userId),
                        const SizedBox(height: 6),
                        // Product
                        _InfoCell(label: 'Product', value: entry.productName),
                        const SizedBox(height: 6),
                        // Req qty + Packed qty side by side
                        Row(
                          children: [
                            Expanded(
                              child: _InfoCell(
                                label: 'Req. Qty',
                                value:
                                    '${entry.displayRequestedQty.toStringAsFixed(3)} ${entry.qsUnit}',
                              ),
                            ),
                            if (isPacked) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: _InfoCell(
                                  label: 'Packed Qty',
                                  value:
                                      '${entry.displayPackedQty.toStringAsFixed(3)} ${entry.qsUnit}',
                                ),
                              ),
                            ],
                          ],
                        ),

                        // Combo badges
                        if (entry.isCombo) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              _Badge(label: 'Combo', color: _kInfo),
                              if (entry.comboProductQty != null)
                                _Badge(
                                  label:
                                      'Min: ${entry.comboProductQty} ${entry.comboUnit ?? ''}',
                                  color: _kWarning,
                                ),
                              if (entry.maxWeightLimit != null)
                                _Badge(
                                  label:
                                      'Max: ${entry.maxWeightLimit} ${entry.comboUnit ?? ''}',
                                  color: _kDanger,
                                ),
                            ],
                          ),
                        ],

                        const SizedBox(height: 10),

                        // ── PACKED: done state ──────────────────────────────
                        if (isPacked)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: _kSuccess.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _kSuccess.withOpacity(0.25),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  size: 13,
                                  color: _kSuccess,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  entry.packedStaffName.isNotEmpty
                                      ? 'By ${entry.packedStaffName}'
                                      : 'Completed',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _kSuccess,
                                  ),
                                ),
                              ],
                            ),
                          )
                        // ── PAST DATE: locked ───────────────────────────────
                        else if (_isPastDate)
                          Container(
                            height: 36,
                            decoration: BoxDecoration(
                              color: _kSubtext.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.event_busy_rounded,
                                  size: 14,
                                  color: _kSubtext,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Past Date',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _kSubtext,
                                  ),
                                ),
                              ],
                            ),
                          )
                        // ── UNPACKED: qty input + save ──────────────────────
                        else ...[
                          GestureDetector(
                            onTap: () {},
                            behavior: HitTestBehavior.opaque,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Qty TextField
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          SizedBox(
                                            height: 40,
                                            child: TextField(
                                              controller: _qtyCtrl,
                                              keyboardType:
                                                  const TextInputType.numberWithOptions(
                                                    decimal: true,
                                                  ),
                                              inputFormatters: [
                                                FilteringTextInputFormatter.allow(
                                                  RegExp(r'^\d*\.?\d*'),
                                                ),
                                              ],
                                              onChanged:
                                                  (_) => setState(
                                                    () => _qtyError = null,
                                                  ),
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: _kInk,
                                              ),
                                              decoration: InputDecoration(
                                                hintText: 'Packed qty',
                                                hintStyle: const TextStyle(
                                                  fontSize: 11,
                                                  color: _kSubtext,
                                                ),
                                                filled: true,
                                                fillColor: const Color(
                                                  0xFFEFF6FF,
                                                ),
                                                contentPadding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                    ),
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  borderSide: const BorderSide(
                                                    color: _kBorder,
                                                  ),
                                                ),
                                                enabledBorder:
                                                    OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                      borderSide: BorderSide(
                                                        color:
                                                            _qtyError != null
                                                                ? _kDanger
                                                                : _kPrimary,
                                                        width: 1.5,
                                                      ),
                                                    ),
                                                focusedBorder:
                                                    OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                      borderSide:
                                                          const BorderSide(
                                                            color: _kPrimary,
                                                            width: 2,
                                                          ),
                                                    ),
                                              ),
                                            ),
                                          ),
                                          if (_qtyError != null) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              _qtyError!,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                color: _kDanger,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    // Save button
                                    SizedBox(
                                      height: 40,
                                      child: ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: _kPrimary,
                                          foregroundColor: _kWhite,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          elevation: 0,
                                        ),
                                        onPressed: _saving ? null : _save,
                                        child:
                                            _saving
                                                ? const SizedBox(
                                                  width: 14,
                                                  height: 14,
                                                  child:
                                                      CircularProgressIndicator(
                                                        color: _kWhite,
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                                : const Text(
                                                  'Save',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                      ),
                                    ),
                                  ],
                                ),
                                // Image error
                                if (_imageError != null) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    _imageError!,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: _kDanger,
                                    ),
                                  ),
                                ],
                                // Status message
                                if (_statusMsg != null) ...[
                                  const SizedBox(height: 5),
                                  Row(
                                    children: [
                                      Icon(
                                        _statusIsError
                                            ? Icons.error_outline_rounded
                                            : Icons
                                                .check_circle_outline_rounded,
                                        size: 12,
                                        color:
                                            _statusIsError
                                                ? _kDanger
                                                : _kSuccess,
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          _statusMsg!,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color:
                                                _statusIsError
                                                    ? _kDanger
                                                    : _kSuccess,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SourceBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kBorder),
        ),
        child: Column(
          children: [
            Icon(icon, size: 28, color: _kPrimary),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _kInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DETAILS DIALOG
// ─────────────────────────────────────────────────────────────────────────────

class _DetailsDialog extends StatelessWidget {
  final PackingEntry entry;
  final ValueChanged<PackingEntry> onViewImage;

  const _DetailsDialog({required this.entry, required this.onViewImage});

  @override
  Widget build(BuildContext context) {
    final isPacked = entry.packed;
    final hasImage = entry.packedImageName.isNotEmpty;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Packing Details · #${entry.changeLogId}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(Icons.close_rounded, color: _kSubtext),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              _StatusBadge(packed: isPacked),
              const Divider(height: 20),

              _DetailRow('Category', entry.productCategoryName),
              _DetailRow('Product', entry.productName),
              _DetailRow('Customer', entry.userName),
              _DetailRow(
                'Req. Qty',
                '${entry.displayRequestedQty.toStringAsFixed(3)} ${entry.qsUnit}',
              ),
              _DetailRow('Date', entry.modifyDate),
              _DetailRow(
                'Session',
                entry.modifyNoon == 'AM' ? 'Morning (AM)' : 'Evening (PM)',
              ),
              _DetailRow('Status', entry.status),
              _DetailRow('Type', entry.type),

              if (isPacked) ...[
                const Divider(height: 20),
                const Text(
                  'Packing Info',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
                const SizedBox(height: 8),
                _DetailRow(
                  'Packed Qty',
                  '${entry.displayPackedQty.toStringAsFixed(3)} ${entry.qsUnit}',
                ),
                if (entry.packedStaffName.isNotEmpty)
                  _DetailRow('Packed By', entry.packedStaffName),
                _DetailRow('Updated At', entry.updatedAt),
              ],

              if (hasImage) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: _PackingImage(
                    imageName: entry.packedImageName,
                    width: double.infinity,
                    height: 160,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () {
                    Navigator.pop(context);
                    onViewImage(entry);
                  },
                  child: const Text(
                    'View Full Image',
                    style: TextStyle(
                      fontSize: 12,
                      color: _kPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: _kSubtext,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                color: _kInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// IMAGE VIEWER DIALOG
// ─────────────────────────────────────────────────────────────────────────────

class _ImageViewerDialog extends StatelessWidget {
  final String imageName;
  const _ImageViewerDialog({required this.imageName});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: InteractiveViewer(
              child: _PackingImage(
                imageName: imageName,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.contain,
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.close_rounded,
                  color: _kWhite,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PACKING IMAGE WIDGET (primary URL → fallback on error)
// ─────────────────────────────────────────────────────────────────────────────

class _PackingImage extends StatefulWidget {
  final String imageName;
  final double width;
  final double height;
  final BoxFit fit;

  const _PackingImage({
    required this.imageName,
    required this.width,
    required this.height,
    required this.fit,
  });

  @override
  State<_PackingImage> createState() => _PackingImageState();
}

class _PackingImageState extends State<_PackingImage> {
  bool _failed = false;

  // Cache-buster changes every minute so Flutter never serves a stale
  // "not found" response for an image that now exists on the server.
  String get _proxyUrl {
    final cacheBust = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    return '${ApiService.packingImageProxyUrl(widget.imageName)}?v=$cacheBust';
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _placeholder();

    return Image.network(
      _proxyUrl,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (_, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _failed = true);
        });
        return _placeholder();
      },
      loadingBuilder: (_, child, event) {
        if (event == null) return child;
        return Container(
          width: widget.width,
          height: widget.height,
          color: _kBg,
          child: const Center(
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: _kPrimary,
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder() => Container(
    width: widget.width,
    height: widget.height,
    color: _kBg,
    child: const Icon(
      Icons.image_not_supported_outlined,
      size: 24,
      color: _kSubtext,
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SMALL SHARED WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final bool packed;
  const _StatusBadge({required this.packed});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color:
            packed ? _kSuccess.withOpacity(0.10) : _kWarning.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color:
              packed ? _kSuccess.withOpacity(0.3) : _kWarning.withOpacity(0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            packed ? Icons.check_circle_rounded : Icons.schedule_rounded,
            size: 12,
            color: packed ? _kSuccess : _kWarning,
          ),
          const SizedBox(width: 4),
          Text(
            packed ? 'Packed' : 'Pending',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: packed ? _kSuccess : _kWarning,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCell extends StatelessWidget {
  final String label;
  final String value;
  const _InfoCell({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12,
            color: _kInk,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: _kDanger),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _kSubtext),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kPrimary,
                foregroundColor: _kWhite,
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_rounded, size: 56, color: _kSubtext),
          SizedBox(height: 12),
          Text(
            'No packing entries found',
            style: TextStyle(
              fontSize: 14,
              color: _kSubtext,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Try adjusting the date, session, or search.',
            style: TextStyle(fontSize: 12, color: _kSubtext),
          ),
        ],
      ),
    );
  }
}
