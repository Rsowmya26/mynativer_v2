// lib/screens/Procurement/purchase_requirement_tracking_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODELS  (mirror get_purchase_requirement response)
// ─────────────────────────────────────────────────────────────────────────────
double _n(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().replaceAll(',', '').trim()) ?? 0;
}

String _qty(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

class PurReqItem {
  final String purReqId;
  final String productName;
  final String categoryName;
  final double requiredQty;
  final double? approvedQty;
  final double? purchasedQty;
  final String? supplierName;
  final String? purchasedSupplierName;
  final String? assignedPurchasePerson;
  final bool isApproved;
  final bool purchaseCompleted;
  final String status;
  final String purchaseDate;
  final int preorderCount;

  const PurReqItem({
    required this.purReqId,
    required this.productName,
    required this.categoryName,
    required this.requiredQty,
    this.approvedQty,
    this.purchasedQty,
    this.supplierName,
    this.purchasedSupplierName,
    this.assignedPurchasePerson,
    required this.isApproved,
    required this.purchaseCompleted,
    required this.status,
    required this.purchaseDate,
    required this.preorderCount,
  });

  /// Supplier to show: planned supplier first, else the one actually bought from.
  String? get displaySupplier {
    for (final s in [supplierName, purchasedSupplierName]) {
      if (s != null && s.trim().isNotEmpty && s != 'null') return s;
    }
    return null;
  }

  factory PurReqItem.fromJson(Map<String, dynamic> j) {
    final status = j['status']?.toString() ?? 'Pending';
    final approvedFlag =
        _n(j['is_approved']) == 1 ||
        status.toLowerCase() == 'approved' ||
        status.toLowerCase() == 'completed';
    return PurReqItem(
      purReqId: j['pur_req_id']?.toString() ?? '',
      productName: j['qs_product_name']?.toString() ?? '',
      categoryName: j['product_category_name']?.toString() ?? '',
      requiredQty: _n(j['required_qty']),
      approvedQty: j['approved_qty'] == null ? null : _n(j['approved_qty']),
      purchasedQty: j['purchased_qty'] == null ? null : _n(j['purchased_qty']),
      supplierName: j['supplier_name']?.toString(),
      purchasedSupplierName: j['purchased_supplier_name']?.toString(),
      assignedPurchasePerson: j['assigned_purchased_person_name']?.toString(),
      isApproved: approvedFlag,
      purchaseCompleted: _n(j['purchase_completed']) == 1,
      status: status,
      purchaseDate:
          j['purchase_date_formatted']?.toString() ??
          j['purchase_date']?.toString() ??
          '',
      preorderCount: (j['preorders'] as List?)?.length ?? 0,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class PurchaseRequirementTrackingScreen extends StatefulWidget {
  const PurchaseRequirementTrackingScreen({Key? key}) : super(key: key);

  @override
  State<PurchaseRequirementTrackingScreen> createState() =>
      _PurchaseRequirementTrackingScreenState();
}

class _PurchaseRequirementTrackingScreenState
    extends State<PurchaseRequirementTrackingScreen> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);

  final ApiService _api = ApiService();

  DateTime _from = DateTime.now();
  DateTime _to = DateTime.now();
  bool _loading = true;
  String _error = '';
  List<PurReqItem> _items = [];
  Map<String, dynamic> _summary = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _pretty(DateTime d) {
    const m = [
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
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final response = await _api.callApi(
        requestTag: 'get_purchase_requirement',
        vcon: {'from_date': _fmt(_from), 'to_date': _fmt(_to)},
        requireAuth: true,
      );
      if (!mounted) return;

      final content = response['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] ?? true) {
        setState(() {
          _error = content['message']?.toString() ?? 'Failed to load data';
          _loading = false;
        });
        return;
      }

      final data = content['data'] as Map<String, dynamic>? ?? {};
      final raw = data['purchase_requirements'] as List? ?? [];
      setState(() {
        _items =
            raw
                .whereType<Map>()
                .map((e) => PurReqItem.fromJson(Map<String, dynamic>.from(e)))
                .toList();
        _summary = Map<String, dynamic>.from(data['summary'] as Map? ?? {});
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = picked;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = picked;
        if (_from.isAfter(_to)) _from = _to;
      }
    });
    _load();
  }

  // ── BUILD ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.pop(context);
          },
        ),
        title: const Text(
          'Purchase Requirements',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: _ink,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: GestureDetector(
                onTap: _load,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: _accentSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.refresh_rounded,
                    color: _accent,
                    size: 18,
                  ),
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
      ),
      body: Column(
        children: [
          _buildDateBar(),
          Expanded(
            child:
                _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error.isNotEmpty
                    ? _buildError()
                    : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          _buildSummaryCards(),
                          const SizedBox(height: 10),
                          Text(
                            'Products (${_items.length})',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (_items.isEmpty)
                            _buildEmpty()
                          else
                            for (int k = 0; k < _items.length; k++)
                              _buildItemCard(_items[k], k + 1),
                        ],
                      ),
                    ),
          ),
        ],
      ),
    );
  }

  // ── DATE RANGE BAR (Stock Entry style field + < > day steppers) ──────────
  void _shiftDate({required bool isFrom, required int days}) {
    setState(() {
      if (isFrom) {
        _from = _from.add(Duration(days: days));
        if (_from.isAfter(_to)) _to = _from;
      } else {
        _to = _to.add(Duration(days: days));
        if (_to.isBefore(_from)) _from = _to;
      }
    });
    _load();
  }

  Widget _stepBtn(IconData icon, VoidCallback onTap) => InkWell(
    onTap: _loading ? null : onTap,
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Icon(icon, size: 24, color: _accent),
    ),
  );

  Widget _dateField(String label, DateTime d, bool isFrom) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            border: Border.all(color: _border),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              _stepBtn(
                Icons.chevron_left_rounded,
                () => _shiftDate(isFrom: isFrom, days: -1),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pickDate(isFrom: isFrom),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          _pretty(d),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Icon(
                        Icons.edit_calendar_rounded,
                        size: 15,
                        color: _accent,
                      ),
                    ],
                  ),
                ),
              ),
              _stepBtn(
                Icons.chevron_right_rounded,
                () => _shiftDate(isFrom: isFrom, days: 1),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _buildDateBar() => Container(
    color: _white,
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
    child: Row(
      children: [
        _dateField('From Date', _from, true),
        const SizedBox(width: 12),
        _dateField('To Date', _to, false),
      ],
    ),
  );

  // ── SUMMARY CARDS (4 in one row) ───────────────────────────────────────────
  Widget _buildSummaryCards() {
    final cards = <_StatData>[
      _StatData(
        'Requirements',
        _n(_summary['total_requirements']),
        Icons.receipt_long_rounded,
        _accent,
      ),
      _StatData(
        'Pending',
        _n(_summary['total_pending']),
        Icons.hourglass_bottom_rounded,
        _warning,
      ),
      _StatData(
        'Approved',
        _n(_summary['total_approved']),
        Icons.verified_rounded,
        _success,
      ),
      _StatData(
        'Completed',
        _n(_summary['total_completed']),
        Icons.task_alt_rounded,
        _accentDeep,
      ),
    ];
    return Row(
      children: [
        for (int i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _statCard(cards[i])),
        ],
      ],
    );
  }

  Widget _statCard(_StatData s) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [s.color, Color.lerp(s.color, Colors.black, 0.18)!],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(14),
      boxShadow: [
        BoxShadow(
          color: s.color.withOpacity(0.25),
          blurRadius: 6,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.22),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(s.icon, size: 16, color: _white),
        ),
        const SizedBox(height: 6),
        Text(
          _qty(s.value),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: _white,
          ),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            s.label,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: _white,
            ),
          ),
        ),
      ],
    ),
  );

  // ── PRODUCT CARD ───────────────────────────────────────────────────────────
  Color _statusColor(PurReqItem i) {
    if (i.purchaseCompleted) return _accentDeep;
    if (i.isApproved) return _success;
    return _warning;
  }

  Widget _buildItemCard(PurReqItem i, int index) {
    final color = _statusColor(i);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // numbered circle avatar
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_accent, _accentDeep],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$index',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i.productName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    if (i.categoryName.isNotEmpty)
                      Text(
                        i.categoryName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _inkLight,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  i.status,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, thickness: 1, color: _border),
          const SizedBox(height: 10),
          // Requested qty + preorders count in one row
          Row(
            children: [
              Expanded(
                child: _row(
                  Icons.shopping_basket_rounded,
                  'Req Qty',
                  _qty(i.requiredQty),
                ),
              ),
              if (i.preorderCount > 0)
                Expanded(
                  child: _row(
                    Icons.event_note_rounded,
                    'Preorders',
                    '${i.preorderCount}',
                  ),
                ),
            ],
          ),
          // Approved qty (+ purchased qty once the purchase is completed)
          if (i.isApproved || i.purchaseCompleted)
            Row(
              children: [
                Expanded(
                  child: _row(
                    Icons.check_circle_rounded,
                    'App Qty',
                    i.approvedQty != null ? _qty(i.approvedQty!) : '—',
                  ),
                ),
                if (i.purchaseCompleted)
                  Expanded(
                    child: _row(
                      Icons.shopping_cart_checkout_rounded,
                      'Pur Qty',
                      i.purchasedQty != null ? _qty(i.purchasedQty!) : '—',
                    ),
                  ),
              ],
            ),
          _row(Icons.event_rounded, 'Pur Date', i.purchaseDate),
          // Supplier name at the bottom once approved
          if (i.isApproved || i.purchaseCompleted) ...[
            const Divider(height: 16, color: _border),
            _row(
              Icons.local_shipping_rounded,
              'Supplier',
              i.displaySupplier ?? 'Not assigned yet',
              valueColor: i.displaySupplier == null ? _inkLight : _ink,
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value, {Color? valueColor}) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 15, color: _inkLight),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _inkLight,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: valueColor ?? _ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: const [
        Icon(Icons.inbox_rounded, size: 48, color: _inkLight),
        SizedBox(height: 8),
        Text(
          'No purchase requirements for this date range',
          style: TextStyle(color: _inkLight, fontSize: 13),
        ),
      ],
    ),
  );

  Widget _buildError() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, size: 44, color: _danger),
          const SizedBox(height: 10),
          Text(
            _error,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _inkLight),
          ),
          const SizedBox(height: 14),
          ElevatedButton(onPressed: _load, child: const Text('Retry')),
        ],
      ),
    ),
  );
}

class _StatData {
  final String label;
  final double value;
  final IconData icon;
  final Color color;
  const _StatData(this.label, this.value, this.icon, this.color);
}
