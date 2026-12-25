// lib/screens/SupplierBill/ManageSupplierBillScreen.dart
//
// Flutter port of ManageSupplierBill.php — flat bills table with week + bill
// type + supplier + session filters, and a per-row Delete action that calls
// update_bill_hide (hide: "true") followed by an auto-reload.
//
// API:
//   WEEKS     → redir.request = "get_week_list"
//   SUPPLIERS → redir.request = "get_suppliers_list"
//   BILLS     → redir.request = "get_manage_supplier_bill"
//               vcon: { from_date, to_date, supplier_id, milk }
//   DELETE    → redir.request = "update_bill_hide"
//               vcon: { bill_id, hide: "true" }

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

// ─── Design tokens ─────────────────────────────────────────────────────────
const Color _kBg = Color(0xFFF5F7FB);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kPrimary = Color(0xFF4F46E5);
const Color _kPrimaryDeep = Color(0xFF4338CA);
const Color _kPrimarySoft = Color(0xFFEAEEFF);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);

// ─────────────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────────────
double _parseNum(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final s = v.toString().replaceAll(',', '').trim();
  if (s.isEmpty) return 0;
  return double.tryParse(s) ?? 0;
}

String _fmtNum(double v, {int dec = 2}) => v.toStringAsFixed(dec);

String _formatDisplayDate(String dateStr) {
  if (dateStr.trim().isEmpty) return 'N/A';
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(dateStr.trim());
  DateTime? dt;
  if (iso != null) {
    dt = DateTime.tryParse(dateStr.trim());
  } else {
    final parts = dateStr.split('-');
    if (parts.length == 3) {
      dt = DateTime.tryParse('${parts[2]}-${parts[1]}-${parts[0]}');
    }
  }
  if (dt == null) return dateStr;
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
  return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
}

/// dd-mm-yyyy (the week payload) → yyyy-mm-dd (what the API expects).
String _ddmmyyyyToIso(String s) {
  final parts = s.trim().split('-');
  if (parts.length != 3) return s;
  return '${parts[2]}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}';
}

// ─────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────
class WeekOption {
  final String weekName;
  final String startDate; // dd-mm-yyyy
  final String endDate;
  const WeekOption({
    required this.weekName,
    required this.startDate,
    required this.endDate,
  });

  factory WeekOption.fromJson(Map<String, dynamic> j) => WeekOption(
    weekName: j['week_name']?.toString() ?? '',
    startDate: j['start_date']?.toString() ?? '',
    endDate: j['end_date']?.toString() ?? '',
  );
}

class SupplierOption {
  final String userId;
  final String firstName;
  final String lastName;
  const SupplierOption({
    required this.userId,
    required this.firstName,
    required this.lastName,
  });

  factory SupplierOption.fromJson(Map<String, dynamic> j) => SupplierOption(
    userId: j['user_id']?.toString() ?? '',
    firstName: j['first_name']?.toString() ?? '',
    lastName: j['last_name']?.toString() ?? '',
  );

  String get display =>
      '$userId - $firstName${lastName.isNotEmpty ? ' $lastName' : ''}';
}

/// A single flat bill row (this page is one-bill-per-row, unlike SupplierBill
/// which groups under supplier + product).
class ManageBill {
  final String billId;
  final String date; // yyyy-mm-dd
  final String billNoon; // AM | PM
  final String supplierId;
  final String supplierName;
  final String productName;
  final double qty;
  final String unitName;
  final double rate;
  final double price;

  const ManageBill({
    required this.billId,
    required this.date,
    required this.billNoon,
    required this.supplierId,
    required this.supplierName,
    required this.productName,
    required this.qty,
    required this.unitName,
    required this.rate,
    required this.price,
  });

  factory ManageBill.fromJson(Map<String, dynamic> j) => ManageBill(
    billId: (j['bill_id'] ?? j['id'])?.toString() ?? '',
    date: (j['date'] ?? j['bill_date'])?.toString() ?? '',
    billNoon: (j['bill_noon'] ?? j['session'])?.toString() ?? 'AM',
    supplierId: j['supplier_id']?.toString() ?? '',
    supplierName: j['supplier_name']?.toString() ?? '',
    productName: j['product_name']?.toString() ?? '',
    qty: _parseNum(j['qty'] ?? j['quantity']),
    unitName: j['unit_name']?.toString() ?? '',
    rate: _parseNum(j['rate']),
    price: _parseNum(j['price']),
  );
}

// ─────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────
class ManageSupplierBillScreen extends StatefulWidget {
  const ManageSupplierBillScreen({super.key});

  @override
  State<ManageSupplierBillScreen> createState() =>
      _ManageSupplierBillScreenState();
}

class _ManageSupplierBillScreenState extends State<ManageSupplierBillScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Accounts';

  @override
  String getAnalyticsPageName() => 'ManageSupplierBill';

  final _api = ApiService();

  // Session
  String _employeeId = '';
  String _employeeName = '';

  // Filter state
  List<WeekOption> _weeks = [];
  WeekOption? _selectedWeek;
  String _sessionFilter = ''; // '' | 'AM' | 'PM'
  String _supplierId = '';
  List<SupplierOption> _suppliers = [];
  bool _suppliersLoading = false;
  final _supplierSearchCtrl = TextEditingController();
  String _supplierSearchQuery = '';

  // Bills
  List<ManageBill> _bills = [];
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  String? _deletingBillId;

  // Toast (root overlay)
  OverlayEntry? _toastEntry;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    _loadEmployee();
    _loadWeeks();
    _loadSuppliers();
  }

  @override
  void dispose() {
    _supplierSearchCtrl.dispose();
    _removeToast();
    super.dispose();
  }

  Future<void> _loadEmployee() async {
    final ctx = await _api.getAuthContext();
    if (!mounted) return;
    setState(() {
      _employeeId = ctx['employee_id'] ?? '';
      _employeeName = ctx['employee_name'] ?? '';
    });
  }

  // ── API: weeks ─────────────────────────────────────────────────────────
  Future<void> _loadWeeks() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_week_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      final raw =
          (content['weeks'] as List? ?? []).whereType<Map<String, dynamic>>();
      final weeks = raw.map(WeekOption.fromJson).toList();
      if (!mounted) return;
      setState(() {
        _weeks = weeks;
        if (weeks.isNotEmpty && _selectedWeek == null) {
          // PHP auto-selects the first (most recent) week.
          _selectedWeek = weeks.first;
        }
      });
    } catch (e) {
      _showToast('Failed to load weeks: $e', _kDanger);
    }
  }

  // ── API: suppliers ─────────────────────────────────────────────────────
  Future<void> _loadSuppliers() async {
    setState(() => _suppliersLoading = true);
    try {
      final data = await _api.callApi(
        requestTag: 'get_suppliers_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      final raw =
          (content['supplier'] as List? ?? [])
              .whereType<Map<String, dynamic>>();
      final list =
          raw.map(SupplierOption.fromJson).toList()..sort((a, b) {
            final na = '${a.firstName} ${a.lastName}'.trim().toLowerCase();
            final nb = '${b.firstName} ${b.lastName}'.trim().toLowerCase();
            return na.compareTo(nb);
          });
      if (!mounted) return;
      setState(() {
        _suppliers = list;
        _suppliersLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _suppliersLoading = false);
      _showToast('Failed to load suppliers: $e', _kDanger);
    }
  }

  // ── API: bills (LIST) ──────────────────────────────────────────────────
  Future<void> _loadBills() async {
    if (_selectedWeek == null) {
      _showToast('Please select a week first', _kWarning);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _loaded = false;
      _bills = [];
    });

    try {
      final fromDate = _ddmmyyyyToIso(_selectedWeek!.startDate);
      final toDate = _ddmmyyyyToIso(_selectedWeek!.endDate);

      final data = await _api.callApi(
        requestTag: 'get_manage_supplier_bill',
        vcon: {
          'from_date': fromDate,
          'to_date': toDate,
          'supplier_id': _supplierId,
          'milk': true, // PHP only has Milk Products on this page
        },
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to load');
      }
      final apiData = content['data'] as Map<String, dynamic>? ?? {};
      final rawBills =
          (apiData['bills'] as List? ?? []).whereType<Map<String, dynamic>>();
      final bills = rawBills.map(ManageBill.fromJson).toList();

      if (!mounted) return;
      setState(() {
        _bills = bills;
        _loading = false;
        _loaded = true;
      });
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '').toLowerCase();
      if (msg.contains('no record') ||
          msg.contains('not found') ||
          msg.contains('no data')) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _loaded = true;
          _bills = [];
        });
      } else {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _loaded = true;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  // ── Client-side session filter (PHP applies bill.bill_noon) ───────────
  List<ManageBill> get _filteredBills {
    if (_sessionFilter.isEmpty) return _bills;
    return _bills.where((b) => b.billNoon == _sessionFilter).toList();
  }

  // ── API: delete bill (update_bill_hide with hide: "true") ─────────────
  Future<void> _deleteBill(ManageBill bill) async {
    final confirmed = await _showDeleteConfirm(bill);
    if (!confirmed) return;

    setState(() => _deletingBillId = bill.billId);
    try {
      final data = await _api.callApi(
        requestTag: 'update_bill_hide',
        vcon: {'bill_id': bill.billId, 'hide': 'true'},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Delete failed');
      }
      _showToast('Bill deleted successfully!', _kSuccess);
      // PHP parity: reload bills after a successful delete.
      await _loadBills();
    } catch (e) {
      _showToast(
        'Failed to delete bill: ${e.toString().replaceFirst('Exception: ', '')}',
        _kDanger,
      );
    } finally {
      if (mounted) setState(() => _deletingBillId = null);
    }
  }

  // ── Toast ──────────────────────────────────────────────────────────────
  void _showToast(String msg, Color color) {
    if (!mounted) return;
    _removeToast();
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder: (_) => _TopToast(message: msg, color: color),
    );
    _toastEntry = entry;
    overlay.insert(entry);
    _toastTimer = Timer(const Duration(seconds: 2), _removeToast);
  }

  void _removeToast() {
    _toastTimer?.cancel();
    _toastTimer = null;
    _toastEntry?.remove();
    _toastEntry = null;
  }

  // ─────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [_buildFilterCard(), _buildBillsCard()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── App bar ────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _kWhite,
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _kInk, size: 24),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_kPrimary, _kPrimaryDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.tune_rounded, size: 18, color: _kWhite),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Manage Supplier Bills',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _kInk,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Filter card ────────────────────────────────────────────────────────
  Widget _buildFilterCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.filter_alt_rounded, size: 16, color: _kPrimary),
              SizedBox(width: 6),
              Text(
                'Filter Options',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          _fieldLabel('Select Week'),
          const SizedBox(height: 4),
          _weekDropdown(),

          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('Bill Type'),
                    const SizedBox(height: 4),
                    _billTypeLocked(),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('Session'),
                    const SizedBox(height: 4),
                    _sessionDropdown(),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          _fieldLabel('Supplier'),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: _supplierSearchField()),
              const SizedBox(width: 8),
              SizedBox(
                height: 42,
                child: ElevatedButton.icon(
                  onPressed: _loading ? null : _loadBills,
                  icon:
                      _loading
                          ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _kWhite,
                            ),
                          )
                          : const Icon(Icons.sync_rounded, size: 16),
                  label: const Text(
                    'Go',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimary,
                    foregroundColor: _kWhite,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fieldLabel(String s) => Text(
    s,
    style: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: _kSubtext,
    ),
  );

  Widget _weekDropdown() {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _kBg,
        border: Border.all(color: _kBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<WeekOption>(
          isExpanded: true,
          value: _selectedWeek,
          hint: const Text('-- Select Week --', style: TextStyle(fontSize: 13)),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _kInk,
          ),
          items:
              _weeks
                  .map(
                    (w) => DropdownMenuItem(
                      value: w,
                      child: Text(w.weekName, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
          onChanged: (w) => setState(() => _selectedWeek = w),
        ),
      ),
    );
  }

  Widget _billTypeLocked() => Container(
    height: 42,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: _kBg,
      border: Border.all(color: _kBorder),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: const [
        Icon(Icons.local_drink_rounded, size: 14, color: _kSuccess),
        SizedBox(width: 6),
        Text(
          'Milk Products',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _kInk,
          ),
        ),
      ],
    ),
  );

  Widget _sessionDropdown() {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _kBg,
        border: Border.all(color: _kBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: _sessionFilter,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _kInk,
          ),
          items: const [
            DropdownMenuItem(value: '', child: Text('All Sessions')),
            DropdownMenuItem(value: 'AM', child: Text('AM')),
            DropdownMenuItem(value: 'PM', child: Text('PM')),
          ],
          onChanged: (v) => setState(() => _sessionFilter = v ?? ''),
        ),
      ),
    );
  }

  Widget _supplierSearchField() {
    final filtered =
        _supplierSearchQuery.isEmpty
            ? _suppliers
            : _suppliers
                .where(
                  (s) => s.display.toLowerCase().contains(
                    _supplierSearchQuery.toLowerCase(),
                  ),
                )
                .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _kBg,
            border: Border.all(color: _kBorder),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              _suppliersLoading
                  ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: _kPrimary,
                    ),
                  )
                  : const Icon(
                    Icons.person_search_rounded,
                    size: 16,
                    color: _kPrimary,
                  ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _supplierSearchCtrl,
                  onChanged: (v) => setState(() => _supplierSearchQuery = v),
                  style: const TextStyle(fontSize: 12.5, color: _kInk),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText:
                        _supplierId.isEmpty
                            ? 'All Suppliers'
                            : _suppliers
                                .firstWhere(
                                  (s) => s.userId == _supplierId,
                                  orElse:
                                      () => const SupplierOption(
                                        userId: '',
                                        firstName: 'All',
                                        lastName: 'Suppliers',
                                      ),
                                )
                                .display,
                    hintStyle: const TextStyle(
                      fontSize: 12.5,
                      color: _kInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (_supplierId.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _supplierId = '';
                      _supplierSearchCtrl.clear();
                      _supplierSearchQuery = '';
                    });
                  },
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: _kSubtext,
                  ),
                )
              else
                const Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 20,
                  color: _kSubtext,
                ),
            ],
          ),
        ),
        if (_supplierSearchQuery.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            constraints: const BoxConstraints(maxHeight: 180),
            decoration: BoxDecoration(
              color: _kWhite,
              border: Border.all(color: _kBorder),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                _supplierTile('', 'All Suppliers'),
                ...filtered.map((s) => _supplierTile(s.userId, s.display)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _supplierTile(String id, String label) {
    final selected = id == _supplierId;
    return InkWell(
      onTap: () {
        setState(() {
          _supplierId = id;
          _supplierSearchCtrl.text = id.isEmpty ? '' : label;
          _supplierSearchQuery = '';
        });
        // PHP parity: picking a supplier from the dropdown auto-loads bills.
        if (_selectedWeek != null) _loadBills();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        color: selected ? _kPrimarySoft : _kWhite,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? _kPrimary : _kInk,
          ),
        ),
      ),
    );
  }

  // ── Bills card ─────────────────────────────────────────────────────────
  Widget _buildBillsCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(
              children: const [
                Icon(Icons.tune_rounded, size: 16, color: _kPrimary),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Manage Supplier Bills',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _kInk,
                    ),
                  ),
                ),
                Text(
                  'Select filters to load and manage bills',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _kSubtext,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _kBorder),
          _buildBillsBody(),
        ],
      ),
    );
  }

  Widget _buildBillsBody() {
    if (!_loaded && !_loading && _error == null) {
      return _emptyInitialState();
    }
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator(color: _kPrimary)),
      );
    }
    if (_error != null && _loaded) {
      return _errorState();
    }

    final bills = _filteredBills;
    if (bills.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          children: [
            const Icon(Icons.receipt_long_outlined, size: 48, color: _kSubtext),
            const SizedBox(height: 12),
            Text(
              _sessionFilter.isEmpty
                  ? 'No bills found for the selected criteria'
                  : 'No bills found for the selected session',
              style: const TextStyle(
                fontSize: 13,
                color: _kSubtext,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowColor: WidgetStateProperty.all(_kBg),
        headingTextStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: _kSubtext,
        ),
        dataTextStyle: const TextStyle(fontSize: 12, color: _kInk),
        columnSpacing: 14,
        horizontalMargin: 12,
        columns: const [
          DataColumn(label: Text('Bill ID')),
          DataColumn(label: Text('Date')),
          DataColumn(label: Text('Session')),
          DataColumn(label: Text('Supplier ID')),
          DataColumn(label: Text('Supplier')),
          DataColumn(label: Text('Product')),
          DataColumn(label: Text('Quantity')),
          DataColumn(label: Text('Rate')),
          DataColumn(label: Text('Amount')),
          DataColumn(label: Text('Actions')),
        ],
        rows: bills.map((b) => _billRow(b)).toList(),
      ),
    );
  }

  DataRow _billRow(ManageBill b) {
    final deleting = _deletingBillId == b.billId;
    return DataRow(
      cells: [
        DataCell(Text(b.billId.isEmpty ? 'N/A' : b.billId)),
        DataCell(Text(_formatDisplayDate(b.date))),
        DataCell(Text(b.billNoon)),
        DataCell(Text(b.supplierId.isEmpty ? 'N/A' : b.supplierId)),
        DataCell(
          Text(
            b.supplierName.isEmpty ? 'N/A' : b.supplierName,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        DataCell(Text(b.productName.isEmpty ? 'N/A' : b.productName)),
        DataCell(Text('${_fmtNum(b.qty)} ${b.unitName}'.trim())),
        DataCell(
          _currencyText(
            '₹ ${_fmtNum(b.rate)}',
            const TextStyle(fontSize: 12, color: _kInk),
          ),
        ),
        DataCell(
          _currencyText(
            '₹ ${_fmtNum(b.price)}',
            const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: _kPrimary,
            ),
          ),
        ),
        DataCell(
          SizedBox(
            height: 32,
            child: ElevatedButton.icon(
              onPressed: deleting ? null : () => _deleteBill(b),
              icon:
                  deleting
                      ? const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _kWhite,
                        ),
                      )
                      : const Icon(Icons.delete_outline_rounded, size: 15),
              label: Text(
                deleting ? 'Deleting' : 'Delete',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kDanger,
                disabledBackgroundColor: _kSubtext,
                foregroundColor: _kWhite,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _currencyText(String formatted, TextStyle valueStyle) {
    // Keep the ₹ symbol lighter, mirroring the rest of the module.
    final spaceIdx = formatted.indexOf(' ');
    final symbol = spaceIdx == -1 ? '' : formatted.substring(0, spaceIdx);
    final value =
        spaceIdx == -1 ? formatted : formatted.substring(spaceIdx + 1);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$symbol ',
            style: valueStyle.copyWith(color: _kSubtext),
          ),
          TextSpan(text: value, style: valueStyle),
        ],
      ),
    );
  }

  Widget _emptyInitialState() => Padding(
    padding: const EdgeInsets.all(40),
    child: Column(
      children: const [
        Icon(Icons.tune_rounded, size: 48, color: _kSubtext),
        SizedBox(height: 12),
        Text(
          'Select week and filters to load bills for management',
          style: TextStyle(
            fontSize: 13,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );

  Widget _errorState() => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        const Icon(Icons.error_outline_rounded, size: 44, color: _kDanger),
        const SizedBox(height: 12),
        Text(
          _error ?? 'Something went wrong',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: _kSubtext),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _loadBills,
          style: ElevatedButton.styleFrom(
            backgroundColor: _kPrimary,
            foregroundColor: _kWhite,
          ),
          child: const Text('Retry'),
        ),
      ],
    ),
  );

  // ── Delete confirmation (mirrors PHP's Swal.fire) ─────────────────────
  Future<bool> _showDeleteConfirm(ManageBill bill) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder:
          (dlgCtx) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            backgroundColor: _kWhite,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: _kDanger.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Center(
                          child: Text('🗑️', style: TextStyle(fontSize: 20)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Are you sure?',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _kInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Do you want to delete bill ${bill.billId} for ${bill.supplierName}?',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _kInk,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(dlgCtx, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _kSubtext,
                            side: const BorderSide(color: _kBorder),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(dlgCtx, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kDanger,
                            foregroundColor: _kWhite,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'Yes, delete it!',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
    return result ?? false;
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Centered toast (matches the rest of the module)
// ─────────────────────────────────────────────────────────────────────────
class _TopToast extends StatefulWidget {
  final String message;
  final Color color;
  const _TopToast({required this.message, required this.color});

  @override
  State<_TopToast> createState() => _TopToastState();
}

class _TopToastState extends State<_TopToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();

  Timer? _fadeTimer;

  @override
  void initState() {
    super.initState();
    _fadeTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) _ctrl.reverse();
    });
  }

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Center(
          child: FadeTransition(
            opacity: _ctrl,
            child: Material(
              color: widget.color,
              elevation: 3,
              borderRadius: BorderRadius.circular(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width - 48,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  child: Text(
                    widget.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _kWhite,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
