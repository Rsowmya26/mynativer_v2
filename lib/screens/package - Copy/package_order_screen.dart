// lib/screens/package/package_order_screen.dart
//
// Package Order Screen — the "Place Package Order" page.
// Opened from the package list (package_activation.dart) with all the data
// that page already loaded: package, slots, default slot, customers,
// employee and the API service.
//
// This file is a `part` of package_activation.dart so it can reuse the shared
// models, theme (_C) and helpers without duplicating them.

part of 'package_activation.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT CATEGORY ICONS (hardcoded, keyed by category_id)
// ─────────────────────────────────────────────────────────────────────────────
const Map<String, String> _kCategoryEmojis = {
  'PCID_00001': '🥛', // Milk
  'PCID_00002': '🥬', // Vegetables
  'PCID_00003': '🌾', // Pulses and Spices
  'PCID_00004': '🛢️', // Oils
  'PCID_00005': '🥜', // Dry Fruits and Nuts
  'PCID_00006': '🍎', // Fruits
  'PCID_00007': '🍚', // Rice and Millets
  'PCID_00008': '🍗', // Non Veg
  'PCID_00009': '🌱', // Micro Greens
  'PCID_00010': '🌾', // Millets
  'PCID_00011': '🍚', // Traditional Rice
  'PCID_00013': '🥫', // Homemade Thokku
  'PCID_00014': '🏠', // Homemade
  'PCID_00015': '🥣', // Batter
  'PCID_00016': '🌿', // Greens
  'PCID_00017': '🍔', // Instant Food
  'PCID_00018': '🐾', // Feed
  'PCID_00019': '🍞', // Flours
  'PCID_00020': '🧈', // Dairy
  'PCID_00021': '🌶️', // Spice
  'PCID_00022': '📦', // Packaged Essentials
  'PCID_00023': '🍫', // Chocolate
  'PCID_00024': '🧪', // Sample Milk
  'PCID_00025': '🎁', // Package
};

/// Emoji for a product category id; falls back to a generic bag emoji.
String _categoryEmoji(String categoryId) =>
    _kCategoryEmojis[categoryId] ?? '🛍️';

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 7 — ORDER SCREEN (separate full-screen page; was a modal sheet)
// ─────────────────────────────────────────────────────────────────────────────

class PackageOrderScreen extends StatefulWidget {
  final ActivePackage pkg;
  final List<PackageSlot> slots;
  final PackageSlot defaultSlot;
  final List<AppUserLite> users;
  final String employeeId;
  final String employeeName;
  final ApiService api;
  final VoidCallback onCompleted;

  /// Optional: customer fixed by the caller. When set, the customer field is
  /// pre-filled and read-only. Null (default) = normal customer search.
  final AppUserLite? presetUser;

  const PackageOrderScreen({
    required this.pkg,
    required this.slots,
    required this.defaultSlot,
    required this.users,
    required this.employeeId,
    required this.employeeName,
    required this.api,
    required this.onCompleted,
    this.presetUser,
  });

  @override
  State<PackageOrderScreen> createState() => _PackageOrderScreenState();
}

class _PackageOrderScreenState extends State<PackageOrderScreen> {
  final ScrollController _scrollCtrl = ScrollController();

  // ── Step: order | subs ────────────────────────────────────────────────────
  String _step = 'order';

  // ── Selection ────────────────────────────────────────────────────────────
  AppUserLite? _selectedUser;
  late DateTime _startDate;
  late DateTime _endDate;
  // null = "All" products; otherwise only this productId is shown in the schedule
  String? _itemFilter;

  // ── Schedule ────────────────────────────────────────────────────────────
  final Map<int, ScheduleDay> _schedule = {};

  // ── Subscription gate ───────────────────────────────────────────────────
  List<_SubscriptionItem> _subs = [];
  List<_LivePackageItem> _livePackages = [];
  // Customer address — comes from `user_details` of the subscription check
  String _userAddress = '';
  String _userMobile = '';
  // Customer already has subscriptions / live packages → staff must confirm
  bool _ackConflicts = false;
  // Checkbox stays locked for a few seconds so the list gets read first
  static const int _ackLockSeconds = 5;
  int _ackWait = 0;
  Timer? _ackTimer;
  bool get _needsAck => _subs.isNotEmpty || _livePackages.isNotEmpty;

  // Wallet check: package value must be covered by the Hyviun wallet credit.
  // closing_balance is ledger style → negative = credit available in wallet.
  double get _walletCredit => _closingBalance < 0 ? -_closingBalance : 0;
  double get _walletShortfall =>
      widget.pkg.packagePrice.toDouble() - _walletCredit;
  bool get _walletInsufficient => _walletShortfall > 0.005;
  bool _subsLoading = false;
  bool _placing = false;

  // ── Payment / Wallet details (from subscription check response) ─────────
  double _closingBalance = 0;

  // ── Autocomplete user search ────────────────────────────────────────────
  final TextEditingController _userCtrl = TextEditingController();
  List<AppUserLite> _userSuggestions = [];
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    _startDate = tomorrow();
    _endDate = addDays(_startDate, widget.pkg.packageDuration - 1);
    // Customer fixed by the caller → pre-select it (field is read-only).
    final preset = widget.presetUser;
    if (preset != null) {
      _selectedUser = preset;
      _userCtrl.text = '${preset.name} (${_shortUserId(preset.userId)})';
    }
    _buildSchedule();
  }

  @override
  void dispose() {
    _ackTimer?.cancel();
    _removeSuggestOverlay();
    _userCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ── Customer suggestions dropdown (floating overlay, white background) ──
  // Rendered in an Overlay so it floats OVER the other fields instead of
  // pushing them down.
  final LayerLink _customerLink = LayerLink();
  final GlobalKey _customerFieldKey = GlobalKey();
  OverlayEntry? _suggestOverlay;

  void _removeSuggestOverlay() {
    _suggestOverlay?.remove();
    _suggestOverlay = null;
  }

  void _syncSuggestOverlay() {
    if (!mounted) return;
    if (!_showSuggestions || _userSuggestions.isEmpty) {
      _removeSuggestOverlay();
      return;
    }
    if (_suggestOverlay == null) {
      _suggestOverlay = OverlayEntry(builder: _buildSuggestOverlay);
      Overlay.of(context).insert(_suggestOverlay!);
    } else {
      _suggestOverlay!.markNeedsBuild();
    }
  }

  Widget _buildSuggestOverlay(BuildContext _) {
    final box = _customerFieldKey.currentContext?.findRenderObject();
    final width = box is RenderBox && box.hasSize ? box.size.width : 300.0;
    final fieldHeight =
        box is RenderBox && box.hasSize ? box.size.height : 48.0;
    return Positioned(
      left: 0,
      top: 0,
      width: width,
      child: CompositedTransformFollower(
        link: _customerLink,
        showWhenUnlinked: false,
        targetAnchor: Alignment.topLeft,
        followerAnchor: Alignment.topLeft,
        offset: Offset(0, fieldHeight + 4),
        child: Material(
          color: _C.white,
          elevation: 8,
          shadowColor: Colors.black45,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: _C.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _C.border),
            ),
            child: ListView.separated(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemCount: _userSuggestions.length,
              separatorBuilder:
                  (_, __) => const Divider(height: 1, color: _C.border),
              itemBuilder: (_, i) {
                final u = _userSuggestions[i];
                return InkWell(
                  onTap: () => _selectUser(u),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            u.name,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _C.ink,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                        Text(
                          _shortUserId(u.userId),
                          style: const TextStyle(
                            fontSize: 11,
                            color: _C.inkLight,
                            decoration: TextDecoration.none,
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

  // ═══════════════════════════════════════════════════════════════════════
  // PRODUCT-LEVEL AVAILABILITY — single source of truth (from backend)
  // ═══════════════════════════════════════════════════════════════════════

  /// Returns the backing PackageProduct for a given productId, or null.
  PackageProduct? _productById(String productId) {
    for (final p in widget.pkg.packageProducts) {
      if (p.productId == productId) return p;
    }
    return null;
  }

  /// Backend-driven availability:
  ///   - DAILY  → allowed any day
  ///   - WEEKDAY → allowed only on listed weekdays
  ///   - unknown / empty rule → don't block
  bool _isProductAllowedOnDate(String productId, DateTime date) {
    final dayName = _kFullDayNames[date.weekday % 7];
    final p = _productById(productId);
    if (p == null) return true;

    if (p.deliveryRule == 'DAILY') return true;
    if (p.deliveryRule == 'WEEKDAY') {
      if (p.allowedWeekdays.isEmpty) return true;
      return p.allowedWeekdays.contains(dayName);
    }
    return true;
  }

  /// Same rule, keyed by PackageProduct (used during initial build).
  bool _isProductValidOnDay(PackageProduct p, String dayName) {
    if (p.deliveryRule == 'DAILY') return true;
    if (p.deliveryRule == 'WEEKDAY') {
      if (p.allowedWeekdays.isEmpty) return true;
      return p.allowedWeekdays.contains(dayName);
    }
    return true;
  }

  // ── Schedule builder — mirrors buildDeliverySchedule() in PHP ───────────
  //  Same population logic as the old code; all rules come from the backend.
  void _buildSchedule() {
    _schedule.clear();
    final duration = widget.pkg.packageDuration;
    final products = widget.pkg.packageProducts;

    // Step 1: For each product, list valid day indices
    final Map<String, List<int>> validDayIdx = {};
    for (int i = 0; i < duration; i++) {
      final date = addDays(_startDate, i);
      final dayName = dayNameOf(date);
      for (final p in products) {
        if (_isProductValidOnDay(p, dayName)) {
          validDayIdx.putIfAbsent(p.productId, () => []).add(i);
        }
      }
    }

    // Step 2: Distribute quantities
    final Map<String, Map<int, double>> productSchedule = {};
    for (final p in products) {
      final days = (validDayIdx[p.productId] ?? []).toList()..sort();
      productSchedule[p.productId] = _distribute(p, days, duration);
    }

    // Step 3: Build day objects
    for (int i = 0; i < duration; i++) {
      final date = addDays(_startDate, i);
      final dayName = dayNameOf(date);
      final dayAbbr = _kDayAbbr[date.weekday % 7];
      final chips = <ScheduleChip>[];

      for (final p in products) {
        final qty = productSchedule[p.productId]?[i] ?? 0;
        if (qty <= 0) continue;
        chips.add(_makeChip(p, qty));
      }

      _schedule[i] = ScheduleDay(
        index: i,
        date: date,
        dayName: dayName,
        dayAbbr: dayAbbr,
        displayDate: fmtDisplayDate(date),
        products: chips,
      );
    }
  }

  /// Mirrors the PHP distribution logic:
  ///   - fixed_per_delivery_qty > 0  → fixed mode + balance chips on last day
  ///   - min_delivery_qty > 0        → min qty mode
  ///   - else                        → even distribution
  Map<int, double> _distribute(
    PackageProduct p,
    List<int> validDays,
    int duration,
  ) {
    final result = <int, double>{};
    if (validDays.isEmpty || p.totalQty <= 0) return result;

    final totalQty = p.totalQty;
    final minQty = p.minDeliveryQty;
    final maxLimit = p.maxWeightLimit > 0 ? p.maxWeightLimit : 999.0;
    final rounding = p.roundingUnit;
    final fixedPerDay = p.fixedPerDeliveryQty;

    if (fixedPerDay > 0) {
      // Fixed mode
      double remaining = totalQty;
      for (final di in validDays) {
        if (remaining <= 0) break;
        final q = remaining < fixedPerDay ? remaining : fixedPerDay;
        result[di] = q;
        remaining = double.parse((remaining - q).toStringAsFixed(4));
      }
      // If there's remaining, schedule multiple balance chips on last day.
      // (In Flutter we simply schedule the remaining quantity as one chip;
      //  the user can split by dragging if needed.)
      if (remaining > 0.0001) {
        final last = validDays.last;
        result[last] = (result[last] ?? 0) + remaining;
      }
    } else if (minQty > 0) {
      final maxDeliveries = (totalQty / minQty).floor();
      final n =
          maxDeliveries < validDays.length ? maxDeliveries : validDays.length;
      if (n == 0) {
        result[validDays.first] = totalQty;
      } else {
        double base = totalQty / n;
        if (rounding > 0) base = (base / rounding).floor() * rounding;
        if (base < minQty) base = minQty;
        if (base > maxLimit) base = maxLimit;
        double assigned = 0;
        for (int i = 0; i < n; i++) {
          final di = validDays[i];
          double q;
          if (i == n - 1) {
            q = double.parse((totalQty - assigned).toStringAsFixed(4));
          } else {
            q = base;
          }
          if (q > 0) {
            result[di] = q;
            assigned += q;
          }
        }
      }
    } else {
      // Even distribution
      final n = validDays.length;
      double base = totalQty / n;
      if (rounding > 0) base = (base / rounding).floor() * rounding;
      if (base > maxLimit) base = maxLimit;
      double assigned = 0;
      for (int i = 0; i < n; i++) {
        final di = validDays[i];
        double q;
        if (i == n - 1) {
          q = double.parse((totalQty - assigned).toStringAsFixed(4));
          if (q > maxLimit) q = maxLimit;
          if (q < 0) q = 0;
        } else {
          q = base;
        }
        if (q > 0) {
          result[di] = q;
          assigned += q;
        }
      }
      // Attach leftover (from rounding) to the last scheduled day
      final leftover = totalQty - assigned;
      if (leftover > 0.001 && result.isNotEmpty) {
        final last = result.keys.reduce((a, b) => a > b ? a : b);
        result[last] = (result[last] ?? 0) + leftover;
      }
    }
    return result;
  }

  ScheduleChip _makeChip(PackageProduct p, double qty) {
    return ScheduleChip(
      productId: p.productId,
      productName: p.productName,
      categoryId: p.categoryId,
      categoryName: p.categoryName,
      unitId: p.unitId,
      unit: p.unit,
      qsProductId: p.qsProductId,
      qsProductName: p.qsProductName,
      qsQty: double.parse(qty.toStringAsFixed(4)),
      qsUnit: p.qsUnit,
      orderQty: qty,
      nativerPrice: p.nativerPrice,
      spuId: p.spuId,
      type: p.type,
      totalQty: p.totalQty,
      maxLimit: p.maxWeightLimit > 0 ? p.maxWeightLimit : 999.0,
      displayQsUnit: p.qsUnit,
      displayQsQty: p.qsQty,
      slotId: widget.defaultSlot.id,
      slotName: widget.defaultSlot.slotName,
      slotDisplay: widget.defaultSlot.displayName,
      slotNoon: widget.defaultSlot.noon,
    );
  }

  // ── Drag & drop ─────────────────────────────────────────────────────────
  /// Moves several chips of one day together ("All" view). Chips whose product
  /// is not available on the target weekday stay where they are.
  void _moveChips(int fromDay, List<int> idxs, int toDay) {
    if (idxs.length == 1) {
      _moveChip(fromDay, idxs.first, toDay);
      return;
    }
    if (fromDay == toDay) return;
    final src = _schedule[fromDay];
    final dst = _schedule[toDay];
    if (src == null || dst == null) return;

    final valid =
        idxs.where((i) => i >= 0 && i < src.products.length).toList()..sort();
    final moving = <ScheduleChip>[];
    final skipped = <ScheduleChip>[];
    for (final i in valid) {
      final c = src.products[i];
      if (_isProductAllowedOnDate(c.productId, dst.date)) {
        moving.add(c);
      } else {
        skipped.add(c);
      }
    }
    if (moving.isEmpty) {
      _Sfx.deny();
      return;
    }

    _Sfx.drop();
    setState(() {
      for (final c in moving) {
        src.products.remove(c);
        dst.products.add(c);
      }
      dst.products.sort((a, b) => a.productName.compareTo(b.productName));
    });

    if (skipped.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: _C.warning,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.all(16),
            content: Text(
              '${skipped.map(_chipName).join(', ')} cannot be '
              'delivered on ${dst.dayName} and stayed on ${src.dayName}.',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        );
    }
  }

  void _moveChip(int fromDay, int chipIdx, int toDay) {
    if (fromDay == toDay) return;
    final src = _schedule[fromDay];
    final dst = _schedule[toDay];
    if (src == null || dst == null) return;
    if (chipIdx < 0 || chipIdx >= src.products.length) return;
    final chip = src.products[chipIdx];

    // Product-wise availability check (backend rules)
    if (!_isProductAllowedOnDate(chip.productId, dst.date)) {
      final p = _productById(chip.productId);
      final allowed = p?.allowedWeekdays.join(', ') ?? '';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: _C.warning,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.all(16),
            content: Text(
              '${_chipName(chip)} (${chip.categoryName}) cannot be delivered on ${dst.dayName}.\n'
              'Available on: $allowed',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        );
      _Sfx.deny();
      return;
    }

    _Sfx.drop();
    setState(() {
      src.products.removeAt(chipIdx);
      dst.products.add(chip);
      dst.products.sort((a, b) => a.productName.compareTo(b.productName));
    });
  }

  void _removeChip(int day, int idx) {
    setState(() {
      _schedule[day]?.products.removeAt(idx);
    });
  }

  // ── Slot picker ─────────────────────────────────────────────────────────
  void _openSlotPicker(int day, int idx) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      backgroundColor: Colors.transparent,
      builder:
          (_) => Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: _C.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Select Delivery Slot',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ...widget.slots.map((s) {
                      final active =
                          _schedule[day]?.products[idx].slotId == s.id;
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            final chip = _schedule[day]?.products[idx];
                            if (chip != null) {
                              chip.slotId = s.id;
                              chip.slotName = s.slotName;
                              chip.slotDisplay = s.displayName;
                              chip.slotNoon = s.noon;
                            }
                          });
                          Navigator.pop(context);
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: active ? _C.primarySoft : _C.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: active ? _C.primary : _C.border,
                              width: active ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 16,
                                color: active ? _C.primary : _C.inkLight,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.slotName,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: active ? _C.primary : _C.ink,
                                      ),
                                    ),
                                    Text(
                                      '${s.startTimeFormatted} - ${s.endTimeFormatted}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: _C.inkLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (active)
                                const Icon(
                                  Icons.check_circle_rounded,
                                  size: 18,
                                  color: _C.primary,
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  void _openBulkSlotPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      backgroundColor: Colors.transparent,
      builder:
          (_) => Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: _C.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Choose Slot',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Applies to every product in the schedule',
                      style: TextStyle(fontSize: 12, color: _C.inkLight),
                    ),
                    const SizedBox(height: 14),
                    ...widget.slots.map((s) {
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            for (final day in _schedule.values) {
                              for (final chip in day.products) {
                                chip.slotId = s.id;
                                chip.slotName = s.slotName;
                                chip.slotDisplay = s.displayName;
                                chip.slotNoon = s.noon;
                              }
                            }
                          });
                          Navigator.pop(context);
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: _C.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _C.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                size: 16,
                                color: _C.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.slotName,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: _C.ink,
                                      ),
                                    ),
                                    Text(
                                      '${s.startTimeFormatted} - ${s.endTimeFormatted}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: _C.inkLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  // ── User autocomplete ───────────────────────────────────────────────────
  /// Display-only: hides the first 5 characters of the user id
  /// (e.g. "UID_00123" -> "00123"). The full id is still used for
  /// search and for all API calls.
  String _shortUserId(String id) => id.length > 5 ? id.substring(5) : id;

  void _onUserSearch(String v) {
    final q = v.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() {
        _userSuggestions = [];
        _showSuggestions = false;
      });
      _syncSuggestOverlay();
      return;
    }
    final filtered =
        widget.users
            .where(
              (u) =>
                  u.name.toLowerCase().contains(q) ||
                  u.userId.toLowerCase().contains(q),
            )
            .take(15)
            .toList();
    setState(() {
      _userSuggestions = filtered;
      _showSuggestions = filtered.isNotEmpty;
    });
    _syncSuggestOverlay();
  }

  void _selectUser(AppUserLite u) {
    setState(() {
      _selectedUser = u;
      _userCtrl.text = '${u.name} (${_shortUserId(u.userId)})';
      _showSuggestions = false;
    });
    _syncSuggestOverlay();
    FocusScope.of(context).unfocus();
  }

  // ── Date pickers ────────────────────────────────────────────────────────
  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: tomorrow(),
      lastDate: tomorrow().add(const Duration(days: 365)),
      confirmText: 'OK',
      cancelText: 'Cancel',
    );
    if (picked != null) {
      _applyStartDate(DateTime(picked.year, picked.month, picked.day));
    }
  }

  void _applyStartDate(DateTime d) {
    setState(() {
      _startDate = d;
      _endDate = addDays(_startDate, widget.pkg.packageDuration - 1);
    });
    _buildSchedule();
  }

  bool get _canGoPrevStart => _startDate.isAfter(tomorrow());
  bool get _canGoNextStart =>
      _startDate.isBefore(tomorrow().add(const Duration(days: 365)));

  // < > arrows: move the start date by one day
  void _shiftStartDate(int delta) {
    final d = addDays(_startDate, delta);
    final min = tomorrow();
    final max = min.add(const Duration(days: 365));
    if (d.isBefore(min) || d.isAfter(max)) return;
    _applyStartDate(DateTime(d.year, d.month, d.day));
  }

  // ── Validation ──────────────────────────────────────────────────────────
  String? _validationError() {
    if (_selectedUser == null) return 'Please select a customer.';
    return null;
  }

  // ── Place order — Step 1: go to subscription gate ──────────────────────
  Future<void> _startSubscriptionCheck() async {
    final err = _validationError();
    if (err != null) {
      _snack(err, _C.danger);
      return;
    }

    setState(() {
      _step = 'subs';
      _subsLoading = true;
      _subs = [];
      _livePackages = [];
      _userAddress = '';
      _userMobile = '';
      _ackConflicts = false;
      _ackWait = 0;
      _closingBalance = 0;
    });
    _ackTimer?.cancel();

    try {
      final resp = await widget.api.callApi(
        requestTag: 'user_start_subscription_list',
        vcon: {'user_id': _selectedUser!.userId},
        requireAuth: true,
      );
      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};
      final raw = (content['subscriptions'] as List?) ?? const [];
      final subs =
          raw
              .whereType<Map>()
              .map((e) => _SubscriptionItem.fromJson(e.cast<String, dynamic>()))
              .toList();
      final rawPkgs = (content['live_packages'] as List?) ?? const [];
      final livePkgs =
          rawPkgs
              .whereType<Map>()
              .map((e) => _LivePackageItem.fromJson(e.cast<String, dynamic>()))
              .toList();
      // Address from `user_details`
      final ud =
          (content['user_details'] as Map?)?.cast<String, dynamic>() ?? {};
      String u(String k) =>
          (ud[k]?.toString() ?? '').trim().replaceAll(RegExp(r'[,\s]+$'), '');
      var addr = [
        u('address'),
        u('address_two'),
        u('area'),
        u('city'),
      ].where((e) => e.isNotEmpty).join(', ');
      final pin = u('pincode');
      if (pin.isNotEmpty) addr = addr.isEmpty ? pin : '$addr - $pin';
      final mobile = (ud['mobile_number']?.toString() ?? '').trim();

      // ── Payment / wallet details ─────────────────────────────────────
      final closing =
          double.tryParse(content['closing_balance']?.toString() ?? '') ?? 0;

      if (!mounted) return;
      setState(() {
        _subs = subs;
        _livePackages = livePkgs;
        _userAddress = addr;
        _userMobile = mobile;
        _closingBalance = closing;
        _subsLoading = false;
      });
      if (subs.isNotEmpty || livePkgs.isNotEmpty) _startAckCountdown();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _subs = [];
        _livePackages = [];
        _userAddress = '';
        _userMobile = '';
        _closingBalance = 0;
        _subsLoading = false;
      });
    }
  }

  // ── Place order — Step 2: actually place ────────────────────────────────
  Future<void> _placeOrder() async {
    if (_placing) return;
    setState(() => _placing = true);

    try {
      final orderItems = <Map<String, dynamic>>[];

      // 1. Package header item on start date
      orderItems.add({
        'type': widget.pkg.type,
        'type_id': widget.pkg.packageId,
        'product_id': widget.pkg.productId,
        'product_name': widget.pkg.productName,
        'category_id': widget.pkg.categoryId,
        'category_name': widget.pkg.categoryName,
        'unit_id': widget.pkg.unitId,
        'unit': widget.pkg.unit,
        'order_qty': 1,
        'spu_id': widget.pkg.spuId,
        'qs_product_id': widget.pkg.qsProductId,
        'qs_product_name': widget.pkg.qsProductName,
        'qs_qty': widget.pkg.qsQty,
        'qs_unit': widget.pkg.qsUnit,
        'slot_id': widget.defaultSlot.id,
        'slot_name': widget.defaultSlot.slotName,
        'modify_date': fmtYmd(_startDate),
        'nativer_price': widget.pkg.packagePrice,
      });

      // 2. Per-day product items
      for (final day in _schedule.values) {
        for (final chip in day.products) {
          orderItems.add({
            'type': chip.type,
            'type_id': widget.pkg.packageId,
            'product_id': chip.productId,
            'product_name': chip.productName,
            'category_id': chip.categoryId,
            'category_name': chip.categoryName,
            'unit_id': chip.unitId,
            'unit': chip.unit,
            'order_qty': 1,
            'spu_id': chip.spuId,
            'qs_product_id': chip.qsProductId,
            'qs_product_name': chip.qsProductName,
            'qs_qty': chip.qsQty,
            'qs_unit': chip.qsUnit,
            'slot_id': chip.slotId,
            'slot_name': chip.slotName,
            'modify_date': fmtYmd(day.date),
            'nativer_price': chip.nativerPrice,
          });
        }
      }

      final noon =
          _schedule[0]?.products.isNotEmpty == true
              ? _schedule[0]!.products.first.slotNoon
              : widget.defaultSlot.noon;

      final resp = await widget.api.callApi(
        requestTag: 'place_package_order',
        vcon: {
          'order_type': 'spu',
          'user_id': _selectedUser!.userId,
          'user_name': _selectedUser!.name,
          'modify_date': fmtYmd(_startDate),
          'modify_noon': noon,
          'slot_id': widget.defaultSlot.id,
          'slot_name': widget.defaultSlot.slotName,
          'added_staff_id': widget.employeeId,
          'added_staff_name': widget.employeeName,
          'package_start_date': fmtYmd(_startDate),
          'package_end_date': fmtYmd(_endDate),
          'order': orderItems,
        },
        requireAuth: true,
      );

      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};
      if (content['error'] == false) {
        final data = (content['data'] as Map?)?.cast<String, dynamic>() ?? {};
        final value =
            double.tryParse(data['order_value']?.toString() ?? '') ?? 0;

        if (!mounted) return;
        _showOrderSuccessDialog(
          customerName: (data['user_name'] ?? _selectedUser!.name).toString(),
          orderValue: value,
        );
      } else {
        _snack(
          content['message']?.toString() ?? 'Failed to place order',
          _C.danger,
        );
      }
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), _C.danger);
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  // ── Order success popup ─────────────────────────────────────────────────
  String _fmtDayMonth(DateTime d) => '${d.day} ${_kMonths[d.month - 1]}';

  void _showOrderSuccessDialog({
    required String customerName,
    required double orderValue,
  }) {
    final period = '${_fmtDayMonth(_startDate)} to ${_fmtDayMonth(_endDate)}';

    Widget row(String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: _C.inkLight,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(child: value),
        ],
      ),
    );

    const valueStyle = TextStyle(
      fontSize: 14,
      color: _C.ink,
      fontWeight: FontWeight.w700,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (dialogCtx) => Dialog(
            backgroundColor: Colors.white,
            insetPadding: const EdgeInsets.symmetric(horizontal: 28),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: _C.success.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                          color: _C.success,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Order Placed! 🎉',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: _C.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your order is confirmed and\nbeing processed.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: _C.inkLight,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F3F8),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        row('Customer', Text(customerName, style: valueStyle)),
                        row('Period', Text(period, style: valueStyle)),
                        row(
                          'Order Value',
                          DefaultTextStyle(
                            style: valueStyle,
                            child: RupeeText(
                              '₹ ${orderValue.toStringAsFixed(2)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _C.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      onPressed: () {
                        Navigator.pop(dialogCtx);
                        widget.onCompleted();
                      },
                      child: const Text(
                        'Great, thanks!',
                        style: TextStyle(
                          fontSize: 16,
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

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: _C.white,
            ),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
  }

  // ── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.white,
      body: SafeArea(
        child: Column(
          children: [
            // Header (back button + title)
            _buildSheetHeader(),
            const Divider(height: 1, color: _C.border),
            // Body
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child:
                    _step == 'order'
                        ? _buildOrderPane(_scrollCtrl)
                        : _buildSubsPane(),
              ),
            ),
            // Footer
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildSheetHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 20, 12),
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
                size: 18,
                color: _C.ink,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_C.primary, _C.primaryDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _step == 'order'
                  ? Icons.shopping_cart_rounded
                  : Icons.notifications_active_rounded,
              color: _C.white,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _step == 'order'
                      ? 'Place Package Order'
                      : 'Active Subscription Check',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _C.ink,
                  ),
                ),
                Text(
                  _step == 'order'
                      ? '${widget.pkg.packageName} - ${widget.pkg.packageDuration} days'
                      : 'Checking subscriptions for ${_selectedUser?.name ?? ''}',
                  style: const TextStyle(fontSize: 11.5, color: _C.inkLight),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // ORDER PANE — customer, dates, day cards, summary
  // ═══════════════════════════════════════════════════════════════════════
  Widget _buildOrderPane(ScrollController scrollCtrl) {
    return ListView(
      key: const ValueKey('order-pane'),
      controller: scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
      children: [
        _buildCustomerField(),
        const SizedBox(height: 14),
        _buildDateRow(),
        const SizedBox(height: 16),
        _buildScheduleHeader(),
        const SizedBox(height: 8),
        _buildPackageItemPills(),
        const SizedBox(height: 10),
        _buildDayCards(),
        const SizedBox(height: 18),
        _buildSummaryPanel(),
      ],
    );
  }

  Widget _buildCustomerField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Customer *',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _C.ink,
          ),
        ),
        const SizedBox(height: 6),
        CompositedTransformTarget(
          link: _customerLink,
          child: Container(
            key: _customerFieldKey,
            decoration: BoxDecoration(
              color: _C.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _C.border),
            ),
            child: TextField(
              controller: _userCtrl,
              // Locked when the customer was fixed by the caller.
              readOnly: widget.presetUser != null,
              decoration: InputDecoration(
                hintText: 'Type to search customer...',
                prefixIcon: const Icon(
                  Icons.person_search_rounded,
                  size: 18,
                  color: _C.primary,
                ),
                suffixIcon:
                    widget.presetUser != null
                        ? const Icon(
                          Icons.lock_outline_rounded,
                          size: 16,
                          color: _C.inkLighter,
                        )
                        : null,
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
              ),
              style: const TextStyle(fontSize: 13, color: _C.ink),
              onChanged: _onUserSearch,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDateRow() {
    return Row(
      children: [
        Expanded(
          child: _dateField(
            label: 'Start Date',
            value: '${_startDate.day} ${_kMonths[_startDate.month - 1]}',
            icon: Icons.edit_calendar_rounded,
            color: _C.primary,
            onTap: _pickStartDate,
            onPrev: _canGoPrevStart ? () => _shiftStartDate(-1) : null,
            onNext: _canGoNextStart ? () => _shiftStartDate(1) : null,
            showArrows: true,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _dateField(
            label: 'End Date',
            value: '${_endDate.day} ${_kMonths[_endDate.month - 1]}',
            icon: Icons.event_available_rounded,
            color: _C.primary,
            onTap: null,
          ),
        ),
      ],
    );
  }

  Widget _arrowBtn(IconData icon, VoidCallback? onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: SizedBox(
        width: 30,
        height: 46,
        child: Icon(
          icon,
          size: 26,
          color: onTap != null ? _C.primary : _C.inkLighter,
        ),
      ),
    );
  }

  // Same look as the Purchase Date field in Stock Entry:
  // bold label on top, 46px outlined box, date text + trailing icon.
  // With showArrows: [<]  date  [>] — tap the date to open the picker.
  Widget _dateField({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    required VoidCallback? onTap,
    VoidCallback? onPrev,
    VoidCallback? onNext,
    bool showArrows = false,
  }) {
    final dateContent = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _C.ink,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Icon(icon, size: 15, color: color),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _C.ink,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 46,
          padding: EdgeInsets.symmetric(horizontal: showArrows ? 2 : 12),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            border: Border.all(color: _C.border),
            borderRadius: BorderRadius.circular(10),
          ),
          child:
              showArrows
                  ? Row(
                    children: [
                      _arrowBtn(Icons.chevron_left_rounded, onPrev),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onTap,
                          child: SizedBox(height: 46, child: dateContent),
                        ),
                      ),
                      _arrowBtn(Icons.chevron_right_rounded, onNext),
                    ],
                  )
                  : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onTap,
                    child: dateContent,
                  ),
        ),
      ],
    );
  }

  // "All" pill + one rounded-rectangle pill per package product.
  // Tap "All" → every product shows in the schedule.
  // Tap a product → only that product shows in the schedule.
  Widget _buildPackageItemPills() {
    final items = widget.pkg.packageProducts;
    if (items.isEmpty) return const SizedBox.shrink();

    Widget pill(String label, bool selected, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? _C.primary : _C.primarySoft,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? _C.primary : _C.primary.withOpacity(0.35),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: selected ? _C.white : _C.primary,
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        pill('All', _itemFilter == null, () {
          setState(() => _itemFilter = null);
        }),
        for (final p in items)
          pill(_pkgProductLabel(p), _itemFilter == p.productId, () {
            setState(() => _itemFilter = p.productId);
          }),
      ],
    );
  }

  Widget _buildScheduleHeader() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Delivery Schedule',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: _C.ink,
            ),
          ),
        ),
        GestureDetector(
          onTap: _openBulkSlotPicker,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _C.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _C.primary),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.layers_rounded, size: 13, color: _C.primary),
                SizedBox(width: 4),
                Text(
                  'Choose Slot',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _C.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // DAY CARDS — the calendar-style grid (from the screenshot)
  // ═══════════════════════════════════════════════════════════════════════
  Widget _buildDayCards() {
    final days =
        _schedule.values.toList()..sort((a, b) => a.index.compareTo(b.index));
    // 3 cards per row. Every card in a row takes the height of the TALLEST
    // card in that same row; each row is only as tall as its own content.
    const gap = 8.0;

    Widget cardFor(int i) => _DayCard(
      day: days[i],
      filterProductId: _itemFilter,
      // Passed so the card can validate drops against backend rules
      isProductAllowedOnDate: _isProductAllowedOnDate,
      onRemoveChip: (idx) => _removeChip(days[i].index, idx),
      onSlotTap: (idx) => _openSlotPicker(days[i].index, idx),
      onChipsDropped:
          (fromDay, idxs) => _moveChips(fromDay, idxs, days[i].index),
    );

    final rows = <Widget>[];
    for (int start = 0; start < days.length; start += 3) {
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int col = 0; col < 3; col++) ...[
                if (col > 0) const SizedBox(width: gap),
                Expanded(
                  child:
                      start + col < days.length
                          ? cardFor(start + col)
                          : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
      if (start + 3 < days.length) rows.add(const SizedBox(height: gap));
    }
    return Column(children: rows);
  }

  // ═══════════════════════════════════════════════════════════════════════
  // SUMMARY PANEL
  // ═══════════════════════════════════════════════════════════════════════
  Widget _buildSummaryPanel() {
    final qtyMap = <String, double>{};
    final nameMap = <String, String>{};
    final unitMap = <String, String>{};
    final totalMap = <String, double>{};

    for (final p in widget.pkg.packageProducts) {
      nameMap[p.productId] = _pkgProductName(p);
      unitMap[p.productId] = p.qsUnit;
      totalMap[p.productId] = p.totalQty;
    }
    for (final day in _schedule.values) {
      for (final c in day.products) {
        qtyMap[c.productId] = (qtyMap[c.productId] ?? 0) + c.orderQty;
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF0F4FF), Color(0xFFE8ECFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFC7D2FE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_rounded, size: 15, color: _C.primaryDeep),
              SizedBox(width: 6),
              Text(
                'Order Summary',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _C.primaryDeep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...qtyMap.entries.map((e) {
            final total = totalMap[e.key] ?? 0;
            final pct = total > 0 ? (e.value / total * 100).clamp(0, 100) : 0.0;
            final over = e.value > total + 0.001;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          nameMap[e.key] ?? '',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _C.ink,
                          ),
                        ),
                      ),
                      Text(
                        '${fmtQty(e.value)} / ${fmtQty(total)} ${unitMap[e.key] ?? ''}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: over ? _C.danger : _C.inkLight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: pct / 100,
                      minHeight: 4,
                      backgroundColor: _C.border,
                      valueColor: AlwaysStoppedAnimation(
                        over
                            ? _C.danger
                            : pct > 80
                            ? _C.warning
                            : _C.success,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 6),
          const Divider(color: Color(0xFFC7D2FE)),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total Order Value',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _C.primaryDeep,
                ),
              ),
              RupeeText(
                '₹ ${widget.pkg.packagePrice.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: _C.primaryDeep,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // SUBSCRIPTION PANE
  // ═══════════════════════════════════════════════════════════════════════
  Widget _buildSubsPane() {
    // Summary card scrolls together with the subscription / package lists.
    return ListView(
      key: const ValueKey('subs-pane'),
      padding: const EdgeInsets.all(16),
      children: [
        _buildPackageSummaryCard(),
        const SizedBox(height: 14),
        _buildPaymentDetailsCard(),
        const SizedBox(height: 14),
        ..._subsBodyChildren(),
      ],
    );
  }

  // ── Summary card (white): package, customer, address, dates, products ───
  Widget _buildPackageSummaryCard() {
    final pkg = widget.pkg;
    final items = pkg.packageProducts;
    final user = _selectedUser;
    final userName = user?.name ?? '';
    final rawUserId = user?.userId ?? '';
    // Display only: hide the first 5 characters (e.g. TFMU_00000001 → 00000001)
    final userId = rawUserId.length > 5 ? rawUserId.substring(5) : rawUserId;

    String d(DateTime x) => '${x.day} ${_kMonths[x.month - 1]} ${x.year}';

    // "qs product name + product qty + unit", e.g. "Almond 500 Grams"
    String itemLabel(PackageProduct p) {
      final name = _pkgProductName(p);
      if (p.productQty <= 0) return name;
      return '$name ${fmtQty(p.productQty)} ${p.unit}'.trim();
    }

    // "• label" entry (same look as the package activation card)
    Widget itemDot(String label) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Container(
            width: 5,
            height: 5,
            decoration: const BoxDecoration(
              color: _C.primary,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: _C.ink,
            ),
          ),
        ),
      ],
    );

    final addressText =
        _subsLoading
            ? 'Fetching address…'
            : _userAddress.isNotEmpty
            ? _userAddress
            : 'Address not available';
    final addressMuted = _subsLoading || _userAddress.isEmpty;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top (white): customer name · id · address ─────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.person_rounded,
                      size: 17,
                      color: _C.inkLight,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _C.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    const Icon(
                      Icons.badge_outlined,
                      size: 16,
                      color: _C.inkLighter,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      userId,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _C.inkLight,
                      ),
                    ),
                    const Spacer(),
                    if (_userMobile.isNotEmpty) ...[
                      const Icon(
                        Icons.phone_rounded,
                        size: 14,
                        color: _C.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _userMobile,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _C.primary,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 7),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.location_on_rounded,
                        size: 16,
                        color: _C.success,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        addressText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          fontStyle:
                              addressMuted
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                          color: addressMuted ? _C.inkLighter : _C.inkLight,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── Bottom: package · items · value · dates · progress ─
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: _C.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        pkg.packageName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: _C.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.inventory_2_rounded,
                            size: 15,
                            color: _C.inkLight,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${items.length}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: _C.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    RupeeText(
                      '₹ ${pkg.packagePrice.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: _C.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${d(_startDate)} to ${d(_endDate)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _C.inkLight,
                  ),
                ),
                const SizedBox(height: 10),
                // Progress (display only): empty bar, 0 / duration
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: const LinearProgressIndicator(
                          value: 0,
                          minHeight: 6,
                          backgroundColor: _C.border,
                          valueColor: AlwaysStoppedAnimation(_C.success),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '0 / ${pkg.packageDuration}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _C.inkLight,
                      ),
                    ),
                  ],
                ),

                // ── Items: "• name qty unit" in two even columns ────────
                if (items.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  for (var i = 0; i < items.length; i += 2)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: itemDot(itemLabel(items[i]))),
                          const SizedBox(width: 10),
                          Expanded(
                            child:
                                i + 1 < items.length
                                    ? itemDot(itemLabel(items[i + 1]))
                                    : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 1234.5 → "1,234.50" (Indian digit grouping: 3154.23 → "3,154.23")
  String _formatIndian(double v) {
    final parts = v.abs().toStringAsFixed(2).split('.');
    String i = parts[0];
    if (i.length > 3) {
      final last3 = i.substring(i.length - 3);
      final groups = <String>[];
      String r = i.substring(0, i.length - 3);
      while (r.length > 2) {
        groups.insert(0, r.substring(r.length - 2));
        r = r.substring(0, r.length - 2);
      }
      if (r.isNotEmpty) groups.insert(0, r);
      i = '${groups.join(',')},$last3';
    }
    return '$i.${parts[1]}';
  }

  // ── Payment Details card (Hyviun Wallet Balance) ────────────────────────
  //   closing_balance  → current wallet balance (ledger style)
  //     • negative  → GREEN  (customer has credit / prepaid in wallet)
  //     • positive  → RED    (customer owes money)
  //
  //   Layout:
  //     Hyviun Wallet Balance      (before this order)
  //     Package Order Value
  //     ─────────────────────
  //     [ Balance in Hyviun Wallet — hero panel, after this order ]
  //     [ alert strip — ONLY when the wallet can't fully cover the price ]
  Widget _buildPaymentDetailsCard() {
    final double price = widget.pkg.packagePrice.toDouble();
    final double before = _closingBalance;
    final double after = before + price; // ledger balance after the order

    // Money split
    final double walletCredit = before < 0 ? -before : 0;
    final double debitFromWallet = walletCredit < price ? walletCredit : price;
    final double toPay = price - debitFromWallet; // not covered by wallet
    final double previousDues = before > 0.005 ? before : 0;

    bool isZero(double v) => v.abs() < 0.005;
    Color colorFor(double v) =>
        isZero(v)
            ? _C.inkLight
            : v < 0
            ? _C.success
            : _C.danger;
    // No +/- sign — the green / red colour already shows credit vs dues
    String ledger(double v) => '₹ ${v.abs().toStringAsFixed(2)}';
    String plain(double v) => '₹ ${v.toStringAsFixed(2)}';

    // Small icon chip used at the start of each row
    Widget chip(IconData icon, Color color) => Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 14, color: color),
    );

    // One aligned row: [chip] label (left) ........ amount (right)
    Widget row(IconData icon, String label, String amount, Color color) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          chip(icon, color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _C.ink,
              ),
            ),
          ),
          RupeeText(
            amount,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      );
    }

    // Caption under the hero label
    final String afterCaption;
    if (isZero(after)) {
      afterCaption = 'Wallet fully used • no dues';
    } else if (after < 0) {
      afterCaption = 'Remaining in wallet after this order';
    } else if (previousDues > 0.005) {
      // Postpaid customer with existing dues → must clear previous dues
      // + this package amount before the activation can proceed.
      afterCaption =
          'Please clear ₹${_formatIndian(after)} due to proceed with '
          'the package Activation.';
    } else {
      afterCaption = 'Outstanding after this order';
    }
    final Color afterColor = colorFor(after);
    final bool hasDues = !isZero(after) && after > 0 && previousDues > 0.005;

    // Alert strip — only when the wallet can't fully cover the package price
    final bool showAlert = toPay > 0.005 && !hasDues;
    String alertText = '';
    if (showAlert) {
      if (debitFromWallet > 0.005) {
        alertText =
            '${plain(debitFromWallet)} debited from wallet  •  '
            '${plain(toPay)} still to pay';
      } else if (previousDues > 0.005) {
        alertText =
            '${plain(toPay)} to be paid  •  includes ${plain(previousDues)} '
            'previous dues';
      } else {
        alertText = '${plain(toPay)} to be paid  •  wallet has no balance';
      }
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header strip ─────────────────────────────────────────────
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: const BoxDecoration(
              color: Color(0xFFF8F9FF),
              border: Border(bottom: BorderSide(color: _C.border)),
            ),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_C.primary, _C.primaryDeep],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    'Payment Details',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _C.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Body ─────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row(
                  Icons.account_balance_wallet_outlined,
                  'Hyviun Wallet Balance',
                  ledger(before),
                  colorFor(before),
                ),
                const SizedBox(height: 11),
                row(
                  Icons.inventory_2_outlined,
                  'Package Order Value',
                  plain(price),
                  _C.ink,
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, thickness: 1, color: _C.border),
                const SizedBox(height: 12),

                // ── Hero: balance after this order ───────────────────
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color:
                        isZero(after)
                            ? const Color(0xFFF2F3F8)
                            : afterColor.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color:
                          isZero(after)
                              ? _C.border
                              : afterColor.withOpacity(0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Balance in Hyviun Wallet',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: _C.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              afterCaption,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: afterColor,
                              ),
                            ),
                            if (hasDues) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Previous due ${plain(previousDues)}  +  '
                                'Package ${plain(price)}  =  ${plain(after)}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: _C.ink,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      // Hide the big amount when the customer already has dues
                      // (the "Please clear ₹X due…" sentence carries the info)
                      if (!hasDues) ...[
                        const SizedBox(width: 8),
                        RupeeText(
                          ledger(after),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: afterColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // ── Alert strip (only if wallet can't cover everything) ──
                if (showAlert) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _C.danger.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 14,
                          color: _C.danger,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            alertText,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _C.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Body below the summary card: loading / empty / lists + confirmation ─
  List<Widget> _subsBodyChildren() {
    if (_subsLoading) {
      return const [
        SizedBox(height: 36),
        Center(child: CircularProgressIndicator()),
      ];
    }
    if (_subs.isEmpty && _livePackages.isEmpty) {
      return [
        const SizedBox(height: 20),
        const Icon(Icons.check_circle_rounded, size: 56, color: _C.success),
        const SizedBox(height: 12),
        const Text(
          'No active subscriptions or packages found',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _C.success,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _walletInsufficient
              ? 'Order cannot be placed until the wallet balance is enough.'
              : 'You can proceed to place the package order.',
          style: const TextStyle(fontSize: 12, color: _C.inkLight),
          textAlign: TextAlign.center,
        ),
        if (_walletInsufficient) ...[
          const SizedBox(height: 14),
          _buildWalletShortNotice(),
        ],
      ];
    }

    final activeSubs = _subs.where((s) => s.status == 'Start').length;
    final activePkgs = _livePackages.where((p) => p.status == 'Start').length;
    final warnParts = <String>[
      if (activeSubs > 0) '$activeSubs active subscription(s)',
      if (activePkgs > 0) '$activePkgs live package(s)',
    ];
    return [
      if (warnParts.isNotEmpty)
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFCA5A5)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: Color(0xFFB91C1C),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'This customer has ${warnParts.join(' and ')} running.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFB91C1C),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      if (_subs.isNotEmpty) ...[
        _subsSectionHeader(
          Icons.autorenew_rounded,
          'Active Subscriptions',
          _subs.length,
        ),
        ..._subs.map((s) => _SubscriptionInfoCard(sub: s)),
      ],
      if (_livePackages.isNotEmpty) ...[
        if (_subs.isNotEmpty) const SizedBox(height: 6),
        _subsSectionHeader(
          Icons.inventory_2_rounded,
          'Live Packages',
          _livePackages.length,
        ),
        ..._livePackages.map(
          (p) => _LivePackageCard(
            item: p,
            isSamePackage: p.packageId == widget.pkg.packageId,
          ),
        ),
      ],
      const SizedBox(height: 8),
      _buildConflictConfirm(),
      const SizedBox(height: 4),
    ];
  }

  // ── Confirmation: tick to enable "Confirm & Place Order" ───────────────
  void _startAckCountdown() {
    _ackTimer?.cancel();
    setState(() => _ackWait = _ackLockSeconds);
    _ackTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _ackWait--;
        if (_ackWait <= 0) {
          _ackWait = 0;
          t.cancel();
        }
      });
    });
  }

  // Red notice: package value is greater than the Hyviun wallet balance
  Widget _buildWalletShortNotice() {
    // Customer already has dues → the red card above explains everything
    if (_closingBalance > 0.005) return const SizedBox.shrink();
    String m(double v) => '₹ ${v.toStringAsFixed(2)}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFCA5A5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.account_balance_wallet_outlined,
            size: 18,
            color: Color(0xFFB91C1C),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Insufficient Hyviun wallet balance. Package value '
              '${m(widget.pkg.packagePrice.toDouble())} is more than the '
              'available wallet balance ${m(_walletCredit)}. '
              'Add ${m(_walletShortfall)} to the wallet to place this order.',
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                color: Color(0xFFB91C1C),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConflictConfirm() {
    // Package value > Hyviun wallet balance → checkbox is blocked
    final blocked = _walletInsufficient;
    final on = _ackConflicts && !blocked;
    final locked = _ackWait > 0 || blocked;
    void toggle() => setState(() => _ackConflicts = !_ackConflicts);
    final box = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: locked ? null : toggle,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: on,
              activeColor: _C.success,
              checkColor: _C.white,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5),
              ),
              side: BorderSide(
                color:
                    on
                        ? _C.success
                        : locked
                        ? _C.border
                        : _C.inkLighter,
                width: 1.6,
              ),
              onChanged:
                  locked
                      ? null
                      : (v) => setState(() => _ackConflicts = v ?? false),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'I have reviewed the active subscriptions and live packages '
                  'listed above for ${_selectedUser?.name ?? 'this customer'}, '
                  'and I agree to proceed with placing this package order '
                  'despite any overlap or conflict with them.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: locked ? _C.inkLighter : _C.inkLight,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (!blocked) return box;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_buildWalletShortNotice(), const SizedBox(height: 12), box],
    );
  }

  Widget _subsSectionHeader(IconData icon, String title, int count) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 16, color: _C.primaryDeep),
          const SizedBox(width: 6),
          Text(
            title,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: _C.ink,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: _C.primarySoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: _C.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // FOOTER
  // ═══════════════════════════════════════════════════════════════════════
  Widget _buildFooter() {
    if (_step == 'subs') {
      final canConfirm =
          !_subsLoading &&
          !_placing &&
          !_walletInsufficient &&
          (!_needsAck || _ackConflicts);
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: const BoxDecoration(
          color: Color(0xFFF8F9FF),
          border: Border(top: BorderSide(color: Color(0xFFE0E7FF))),
        ),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _step = 'order'),
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _C.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _C.border),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.arrow_back_rounded, size: 15, color: _C.ink),
                      SizedBox(width: 4),
                      Text(
                        'Back',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _C.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: GestureDetector(
                onTap: canConfirm ? _placeOrder : null,
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color:
                        _placing
                            ? _C.border
                            : canConfirm
                            ? _C.success
                            : _C.inkLighter,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child:
                      _placing
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                _C.white,
                              ),
                            ),
                          )
                          : const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 15,
                                color: _C.white,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Confirm & Place Order',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _C.white,
                                ),
                              ),
                            ],
                          ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final err = _validationError();
    final canPlace = err == null;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FF),
        border: Border(top: BorderSide(color: Color(0xFFE0E7FF))),
      ),
      child: Column(
        children: [
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 13,
                    color: _C.danger,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    err,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: _C.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _C.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _C.border),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _C.ink,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: GestureDetector(
                  onTap: canPlace ? _startSubscriptionCheck : null,
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient:
                          canPlace
                              ? const LinearGradient(
                                colors: [_C.primary, _C.primaryDeep],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                              : null,
                      color: canPlace ? null : _C.border,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 15,
                          color: _C.white,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Place Package Order',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _C.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 8 — DAY CARD (calendar-style card from the screenshot)
// ─────────────────────────────────────────────────────────────────────────────

/// How many product chips a day card shows before "View more (+N)".
const int _kMaxVisibleChips = 2;

class _DayCard extends StatelessWidget {
  final ScheduleDay day;

  /// null = show all products; otherwise show only this product.
  final String? filterProductId;
  final void Function(int chipIdx) onRemoveChip;
  final void Function(int chipIdx) onSlotTap;
  final void Function(int fromDay, List<int> chipIdxs) onChipsDropped;

  /// Product-wise availability validator (from _PackageOrderScreenState).
  /// Returns true if [productId] can be delivered on [date] per backend rules.
  final bool Function(String productId, DateTime date) isProductAllowedOnDate;

  const _DayCard({
    required this.day,
    this.filterProductId,
    required this.onRemoveChip,
    required this.onSlotTap,
    required this.onChipsDropped,
    required this.isProductAllowedOnDate,
  });

  Map<String, dynamic> _dragItem(int i) {
    final c = day.products[i];
    return {
      'chipIdx': i,
      'productId': c.productId,
      'productName': _chipName(c),
      'qtyLabel': '${fmtQty(c.qsQty)} ${c.qsUnit}',
      'emoji': _chipEmoji(c),
    };
  }

  List<Map<String, dynamic>> _itemsOf(Map<String, dynamic> d) =>
      ((d['items'] as List?) ?? const []).cast<Map<String, dynamic>>();

  bool _allowedHere(Map<String, dynamic> it) =>
      isProductAllowedOnDate(it['productId'] as String? ?? '', day.date);

  @override
  Widget build(BuildContext context) {
    return DragTarget<Map<String, dynamic>>(
      onWillAcceptWithDetails: (details) {
        // Group drag ("All"): ok if at least one product can land here.
        final ok = _itemsOf(details.data).any(_allowedHere);
        if (ok) {
          _Sfx.tick(); // hovering over a valid day
        } else {
          _Sfx.deny(); // nothing can be delivered on that weekday
        }
        return ok;
      },
      onAcceptWithDetails: (details) {
        final data = details.data;
        final fromDay = data['fromDay'] as int;
        _movingGroupDay.value = null; // the dragged chip may be unmounted now
        final idxs = [
          for (final it in _itemsOf(data))
            if (_allowedHere(it)) it['chipIdx'] as int,
        ];
        if (idxs.isNotEmpty) onChipsDropped(fromDay, idxs);
      },
      builder: (context, candidate, rejected) {
        final isHovering = candidate.isNotEmpty;
        final isDenied = rejected.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          // small minimum so an empty day is still an easy drop target
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color:
                isDenied
                    ? const Color(0xFFFFEBEE)
                    : isHovering
                    ? _C.primarySoft
                    : _C.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color:
                  isDenied
                      ? _C.danger
                      : isHovering
                      ? _C.primary
                      : _C.border,
              width: isHovering || isDenied ? 1.6 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header: Day X | Thu, 15 Oct ───────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'Day ${day.index + 1}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      color: _C.primary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${day.dayAbbr}, ${day.date.day} ${_kMonths[day.date.month - 1]}',
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: _C.inkLight,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // ── Product chips ────────────────────────────────────────
              Builder(
                builder: (context) {
                  // Original indices are kept so remove / slot / move /
                  // drag callbacks still point at the right chip.
                  final visible = <int>[
                    for (int i = 0; i < day.products.length; i++)
                      if (filterProductId == null ||
                          day.products[i].productId == filterProductId)
                        i,
                  ];
                  if (visible.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: Text(
                          day.products.isEmpty ? 'No delivery' : '—',
                          style: TextStyle(
                            fontSize: 9.5,
                            color: _C.inkLighter,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    );
                  }
                  return ClipRect(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          int k = 0;
                          k < visible.length && k < _kMaxVisibleChips;
                          k++
                        )
                          _DayChip(
                            chip: day.products[visible[k]],
                            fromDay: day.index,
                            chipIdx: visible[k],
                            onRemove: () => onRemoveChip(visible[k]),
                            onSlotTap: () => onSlotTap(visible[k]),
                            // "All" selected → the whole day moves together.
                            // A single product selected → only that product.
                            dragItems: [
                              for (final i
                                  in (filterProductId == null
                                      ? List<int>.generate(
                                        day.products.length,
                                        (n) => n,
                                      )
                                      : [visible[k]]))
                                _dragItem(i),
                            ],
                          ),
                        if (visible.length > _kMaxVisibleChips)
                          _viewMoreButton(
                            context,
                            visible.length - _kMaxVisibleChips,
                          ),
                      ],
                    ),
                  );
                },
              ),
              if (isHovering && candidate.first != null)
                _incomingPreview(_itemsOf(candidate.first!)),
              if (isDenied && !isHovering) _deniedNote(day.dayName),
            ],
          ),
        );
      },
    );
  }

  // ── "Drop to move" preview shown on the day under the finger ────────────
  Widget _incomingPreview(List<Map<String, dynamic>> items) {
    final ok = items.where(_allowedHere).toList();
    final rows = ok.take(3).toList();
    final more = ok.length - rows.length;
    final partial = ok.length < items.length;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      builder:
          (_, t, child) => Opacity(
            opacity: t,
            child: Transform.scale(scale: 0.9 + 0.1 * t, child: child),
          ),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: _C.primary.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _C.primary.withOpacity(0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.south_rounded, size: 12, color: _C.primary),
                const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    partial
                        ? 'Drop to move ${ok.length} of ${items.length} items'
                        : 'Drop to move ${ok.length} ${ok.length == 1 ? 'item' : 'items'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: _C.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            for (final it in rows)
              Text(
                '${it['emoji'] ?? ''} ${it['productName'] ?? ''} ${it['qtyLabel'] ?? ''}'
                    .trim(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9.5, color: _C.inkLight),
              ),
            if (more > 0)
              Text(
                '+$more more',
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: _C.inkLight,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _deniedNote(String weekdayName) {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.block_rounded, size: 12, color: _C.danger),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              weekdayName.isEmpty
                  ? 'Not available'
                  : 'Not available on $weekdayName',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: _C.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── "View more (+N)" button ─────────────────────────────────────────────
  Widget _viewMoreButton(BuildContext context, int extra) {
    return GestureDetector(
      onTap: () => _showAllProductsPopup(context),
      child: Container(
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _C.primarySoft,
          borderRadius: BorderRadius.circular(9),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'View more (+$extra)',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: _C.primary,
            ),
          ),
        ),
      ),
    );
  }

  // ── Small popup listing every product of the day ────────────────────────
  void _showAllProductsPopup(BuildContext context) {
    showDialog(
      context: context,
      builder:
          (dialogCtx) => Dialog(
            backgroundColor: _C.white,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 28,
              vertical: 40,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360, maxHeight: 460),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Day ${day.index + 1}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: _C.primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${day.dayAbbr}, ${day.date.day} ${_kMonths[day.date.month - 1]}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _C.inkLight,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.pop(dialogCtx),
                          child: const Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: _C.inkLight,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tap to change slot • Long-press to remove',
                      style: TextStyle(fontSize: 10, color: _C.inkLighter),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: day.products.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final c = day.products[i];
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              Navigator.pop(dialogCtx);
                              onSlotTap(i);
                            },
                            onLongPress: () {
                              Navigator.pop(dialogCtx);
                              onRemoveChip(i);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: _C.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _C.border),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _chipName(c),
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: _C.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${fmtQty(c.qsQty)} ${c.qsUnit}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: _C.inkLight,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _C.primarySoft,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.schedule_rounded,
                                          size: 12,
                                          color: _C.primary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          c.slotName,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: _C.primary,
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
                  ],
                ),
              ),
            ),
          ),
    );
  }
}

/// Name shown for a schedule chip: qs_product_name (falls back to product_name).
String _chipName(ScheduleChip c) =>
    c.qsProductName.isNotEmpty ? c.qsProductName : c.productName;

/// Name shown for a package product: qs_product_name (falls back to product_name).
String _pkgProductName(PackageProduct p) =>
    p.qsProductName.isNotEmpty ? p.qsProductName : p.productName;

/// "qs_product_name qs_qty qs_unit", e.g. "Almond 0.25 Kg".
String _pkgProductLabel(PackageProduct p) =>
    p.qsQty > 0
        ? '${_pkgProductName(p)} ${fmtQty(p.qsQty)} ${p.qsUnit}'.trim()
        : _pkgProductName(p);

/// Emoji for a schedule chip: cow / buffalo for milk, else its category emoji.
String _chipEmoji(ScheduleChip chip) {
  final isMilk =
      chip.categoryId == 'PCID_00001' || chip.categoryId == 'PCID_00024';
  if (isMilk) {
    return chip.productName.toLowerCase().contains('buffalo') ? '🐃' : '🐄';
  }
  return _categoryEmoji(chip.categoryId);
}

// ── Drag & drop sound effects ───────────────────────────────────────────────
// Short tones are generated in code (16-bit WAV), so no audio assets are needed.
// Needs these imports in package_activation.dart (this file is a `part`):
//   import 'dart:math' as math;
//   import 'dart:typed_data';
//   import 'package:audioplayers/audioplayers.dart';
//   import 'package:flutter/services.dart';
class _Sfx {
  static final AudioPlayer _player = AudioPlayer();
  static final Uint8List _pick = _wav(380, 640, 130, 0.35); // rising swoosh
  static final Uint8List _tick = _wav(950, 950, 35, 0.16); // soft tick
  static final Uint8List _drop = _wav(560, 190, 170, 0.42); // falling thud
  static final Uint8List _deny = _wav(230, 150, 190, 0.30); // low buzz

  static void pickUp() => _play(_pick);
  static void tick() => _play(_tick);
  static void drop() => _play(_drop);
  static void deny() => _play(_deny);

  static Future<void> _play(Uint8List bytes) async {
    try {
      await _player.stop();
      await _player.play(BytesSource(bytes, mimeType: 'audio/wav'));
    } catch (_) {
      SystemSound.play(SystemSoundType.click); // fallback
    }
  }

  /// Sine sweep from [f0] to [f1] Hz, [ms] long, with a fade-in/out envelope.
  static Uint8List _wav(double f0, double f1, int ms, double volume) {
    const rate = 22050;
    final n = rate * ms ~/ 1000;
    final data = ByteData(44 + n * 2);
    void str(int off, String t) {
      for (var i = 0; i < t.length; i++) {
        data.setUint8(off + i, t.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + n * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); // PCM
    data.setUint16(22, 1, Endian.little); // mono
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, n * 2, Endian.little);

    var phase = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / n;
      final f = f0 + (f1 - f0) * t;
      phase += 2 * math.pi * f / rate;
      final env = math.min(1.0, math.min(t / 0.08, (1 - t) / 0.35));
      final v = (math.sin(phase) * env * volume * 32767).round();
      data.setInt16(44 + i * 2, v, Endian.little);
    }
    return data.buffer.asUint8List();
  }
}

/// Which day's products are currently being dragged as a group (null = none).
/// Lets the other chips of that day fade + show "Moving" while the group drags.
final ValueNotifier<int?> _movingGroupDay = ValueNotifier<int?>(null);

class _DayChip extends StatelessWidget {
  final ScheduleChip chip;
  final int fromDay;
  final int chipIdx;
  final VoidCallback onRemove;
  final VoidCallback onSlotTap;

  /// Everything that travels with this chip when it is dragged
  /// (all of the day's products in the "All" view, otherwise just itself).
  final List<Map<String, dynamic>> dragItems;

  const _DayChip({
    required this.chip,
    required this.fromDay,
    required this.chipIdx,
    required this.onRemove,
    required this.onSlotTap,
    required this.dragItems,
  });

  bool get _isGroup => dragItems.length > 1;

  @override
  Widget build(BuildContext context) {
    final isMilk =
        chip.categoryId == 'PCID_00001' || chip.categoryId == 'PCID_00024';
    final isBuffalo = chip.productName.toLowerCase().contains('buffalo');
    final bg =
        isMilk ? (isBuffalo ? _C.buffalo : _C.milk) : const Color(0xFFEAEEFF);
    final icon =
        isMilk
            ? (isBuffalo
                ? const Text('🐃', style: TextStyle(fontSize: 14))
                : const Text('🐄', style: TextStyle(fontSize: 14)))
            : Text(
              _categoryEmoji(chip.categoryId),
              style: const TextStyle(fontSize: 14),
            );

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: ValueListenableBuilder<int?>(
        valueListenable: _movingGroupDay,
        builder: (context, movingDay, _) {
          // While a group drag from this day is active, every chip of the day
          // shows as "in transit". The Draggable itself always stays mounted so
          // the drag in progress is never interrupted.
          final inTransit = movingDay == fromDay;
          return Draggable<Map<String, dynamic>>(
            data: {'fromDay': fromDay, 'items': dragItems},
            dragAnchorStrategy: (_, __, ___) => const Offset(80, 34),
            onDragStarted: () {
              HapticFeedback.lightImpact();
              _Sfx.pickUp();
              if (_isGroup) _movingGroupDay.value = fromDay;
            },
            onDragEnd: (_) {
              if (_movingGroupDay.value == fromDay) {
                _movingGroupDay.value = null;
              }
            },
            feedback: _dragFeedback(),
            childWhenDragging: _ghost(bg, icon),
            child: inTransit ? _ghost(bg, icon) : _chipBody(bg, icon),
          );
        },
      ),
    );
  }

  Widget _ghost(Color bg, Widget icon) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Opacity(opacity: 0.4, child: _chipBody(bg, icon)),
        Positioned(
          top: 4,
          right: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: _C.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'Moving',
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The card under the finger: lists exactly which items are being moved.
  Widget _dragFeedback() {
    final rows = dragItems.take(4).toList();
    final more = dragItems.length - rows.length;
    return Material(
      color: Colors.transparent,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.8, end: 1.0),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        builder:
            (_, sc, child) => Transform.scale(
              scale: sc,
              child: Transform.rotate(angle: -0.03, child: child),
            ),
        child: SizedBox(
          width: 178,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (_isGroup)
                for (final o in const [
                  [12.0, 0.4],
                  [6.0, 0.7],
                ])
                  Positioned.fill(
                    left: o[0],
                    top: o[0],
                    right: -o[0],
                    bottom: -o[0],
                    child: Opacity(
                      opacity: o[1],
                      child: Container(
                        decoration: BoxDecoration(
                          color: _C.primarySoft,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _C.primary.withOpacity(0.5),
                          ),
                        ),
                      ),
                    ),
                  ),
              Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                decoration: BoxDecoration(
                  color: _C.white.withOpacity(0.95),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _C.primary, width: 1.6),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.25),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.layers_rounded,
                          size: 14,
                          color: _C.primary,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            _isGroup ? 'Moving together' : 'Moving',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: _C.primary,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _C.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${dragItems.length}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final it in rows)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          children: [
                            Text(
                              '${it['emoji'] ?? ''}',
                              style: const TextStyle(fontSize: 14),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                '${it['productName'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _C.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${it['qtyLabel'] ?? ''}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: _C.inkLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (more > 0)
                      Text(
                        '+$more more',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: _C.inkLight,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chipBody(Color bg, Widget icon) {
    return GestureDetector(
      onLongPress: onRemove,
      onTap: onSlotTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        decoration: BoxDecoration(
          color: _C.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: _C.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: icon,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _chipName(chip),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: _C.ink,
                        ),
                      ),
                      Text(
                        '${fmtQty(chip.qsQty)} ${chip.qsUnit}',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: _C.inkLight,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            // Slot of THIS product (tap the chip to change it)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: _C.primarySoft,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    size: 10,
                    color: _C.primary,
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      chip.slotName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: _C.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 9 — SUBSCRIPTION CHECK (model + card)
// Data read from `user_start_subscription_list` (subscriptions + live_packages);
// used only on this screen.
// ─────────────────────────────────────────────────────────────────────────────

class _SubscriptionItem {
  final String subscriptionId;
  final String productName;
  final String categoryId;
  final String categoryName;
  final String qsProductId;
  final String qty;
  final String unitName;
  final String status; // Start | Stop | Pause
  final String noon;
  final String slotName;
  final String orderIntervalId;
  final String orderIntervalName;
  final String dayOfWeek;
  final String dateOfMonth;
  final int packetQuarter;
  final int packetHalf;
  final int packetFull;

  const _SubscriptionItem({
    required this.subscriptionId,
    required this.productName,
    required this.categoryId,
    required this.categoryName,
    required this.qsProductId,
    required this.qty,
    required this.unitName,
    required this.status,
    required this.noon,
    required this.slotName,
    required this.orderIntervalId,
    required this.orderIntervalName,
    required this.dayOfWeek,
    required this.dateOfMonth,
    required this.packetQuarter,
    required this.packetHalf,
    required this.packetFull,
  });

  factory _SubscriptionItem.fromJson(Map<String, dynamic> j) {
    String t(String k) => j[k]?.toString() ?? '';
    int n(String k) => (double.tryParse(t(k)) ?? 0).toInt();
    return _SubscriptionItem(
      subscriptionId: t('subscription_id'),
      productName: t('product_name'),
      categoryId: t('product_category_id'),
      categoryName: t('product_category_name'),
      qsProductId: t('qs_product_id'),
      qty: t('qty'),
      unitName: t('unit_name'),
      status: t('status'),
      noon: t('noon'),
      slotName: t('slot_name'),
      orderIntervalId: t('order_interval_id'),
      orderIntervalName: t('order_interval_name'),
      dayOfWeek: t('day_of_week'),
      dateOfMonth: t('date_of_month'),
      packetQuarter: n('packet_quarter'),
      packetHalf: n('packet_half'),
      packetFull: n('packet_full'),
    );
  }

  /// Slot column: slot name when the API sends one, otherwise AM / PM.
  String get sessionLabel => slotName.isNotEmpty ? slotName : noon;
}

/// One entry of `live_packages` from `user_start_subscription_list`.
class _LivePackageItem {
  final String referenceId;
  final String packageId;
  final String packageName;
  final String startDate; // yyyy-MM-dd
  final String endDate; // yyyy-MM-dd
  final String duration;
  final int daysUntilEnd;
  final String endsInLabel;
  final String status;
  final String slotName;

  const _LivePackageItem({
    required this.referenceId,
    required this.packageId,
    required this.packageName,
    required this.startDate,
    required this.endDate,
    required this.duration,
    required this.daysUntilEnd,
    required this.endsInLabel,
    required this.status,
    required this.slotName,
  });

  factory _LivePackageItem.fromJson(Map<String, dynamic> j) {
    String t(String k) => j[k]?.toString() ?? '';
    return _LivePackageItem(
      referenceId: t('reference_id'),
      packageId: t('package_id'),
      packageName: t('package_name'),
      startDate: t('start_date'),
      endDate: t('end_date'),
      duration: t('duration'),
      daysUntilEnd: (double.tryParse(t('days_until_end')) ?? 0).toInt(),
      endsInLabel: t('ends_in_label'),
      status: t('status'),
      slotName: t('slot_name'),
    );
  }

  /// "2026-10-15" → "15 Oct 2026" (falls back to the raw text).
  static String prettyDate(String ymd) {
    final d = DateTime.tryParse(ymd);
    if (d == null) return ymd;
    return '${d.day} ${_kMonths[d.month - 1]} ${d.year}';
  }
}

/// Read-only card for a live package (same look as the subscription card).
class _LivePackageCard extends StatelessWidget {
  final _LivePackageItem item;
  final bool isSamePackage;
  const _LivePackageCard({required this.item, this.isSamePackage = false});

  String get _emoji {
    final n = item.packageName.toLowerCase();
    if (n.contains('buffalo')) return '🐃';
    if (n.contains('milk')) return '🐄';
    return '📦';
  }

  Color get _statusColor {
    if (item.status == 'Start') return _C.success;
    if (item.status == 'Stop') return _C.danger;
    if (item.status == 'Pause') return _C.warning;
    return _C.inkLight;
  }

  // Urgency of the "ends in" pill
  Color get _endsColor {
    if (item.daysUntilEnd <= 7) return _C.danger;
    if (item.daysUntilEnd <= 15) return _C.warning;
    return _C.primary;
  }

  Widget _dateCol(String label, String value, {bool end = false}) => Expanded(
    child: Column(
      crossAxisAlignment:
          end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: _C.inkLight)),
        const SizedBox(height: 1),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _C.ink,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSamePackage ? _C.danger.withOpacity(0.6) : _C.border,
        ),
        boxShadow: [
          BoxShadow(
            color: _C.ink.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Icon + name/duration + status ──────────────────────────
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _C.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Text(_emoji, style: const TextStyle(fontSize: 20)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.packageName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _C.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.duration} Days  •  ${item.referenceId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: _C.inkLight,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor.withOpacity(0.09),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _statusColor.withOpacity(0.25)),
                  ),
                  child: Text(
                    item.status,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(color: _C.border, height: 1),
            const SizedBox(height: 12),

            // ── Start | End | Slot ─────────────────────────────────────
            Row(
              children: [
                _dateCol('Start', _LivePackageItem.prettyDate(item.startDate)),
                _dateCol('End', _LivePackageItem.prettyDate(item.endDate)),
                _dateCol(
                  'Slot',
                  item.slotName.isNotEmpty ? item.slotName : '-',
                  end: true,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ── Ends-in pill (+ same-package hint) ─────────────────────
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (item.endsInLabel.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _endsColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.hourglass_bottom_rounded,
                          size: 13,
                          color: _endsColor,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          item.endsInLabel,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _endsColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (isSamePackage)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _C.danger.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.copy_rounded, size: 13, color: _C.danger),
                        SizedBox(width: 5),
                        Text(
                          'Same package',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _C.danger,
                          ),
                        ),
                      ],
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

/// Same look as the card on the "My Subscription" screen (read-only here).
class _SubscriptionInfoCard extends StatelessWidget {
  final _SubscriptionItem sub;
  const _SubscriptionInfoCard({required this.sub});

  bool get _isMilk => sub.categoryId == 'PCID_00001';
  bool get _isCow => sub.qsProductId == 'QPID_00001';
  bool get _isBuffalo => sub.qsProductId == 'QPID_00002';

  Color get _iconBg {
    if (!_isMilk) return const Color(0xFFEAEEFF);
    if (_isCow) return const Color(0xFFE8F5E9);
    if (_isBuffalo) return const Color(0xFFFFF3E0);
    return const Color(0xFFEAEEFF);
  }

  Color get _packetStripBg {
    if (_isCow) return const Color(0xFFE8F5E9);
    if (_isBuffalo) return const Color(0xFFFFF3E0);
    return const Color(0xFFEAEEFF);
  }

  Color get _packetColor {
    if (_isCow) return Colors.green;
    if (_isBuffalo) return Colors.orange;
    return _C.primary;
  }

  Color get _statusColor {
    if (sub.status == 'Start') return _C.success;
    if (sub.status == 'Stop') return _C.danger;
    if (sub.status == 'Pause') return _C.warning;
    return _C.inkLight;
  }

  Widget _iconWidget() {
    if (_isCow) return const Text('🐄', style: TextStyle(fontSize: 20));
    if (_isBuffalo) return const Text('🐃', style: TextStyle(fontSize: 20));
    return Text(
      _categoryEmoji(sub.categoryId),
      style: const TextStyle(fontSize: 20),
    );
  }

  String get _qtyText {
    final q = double.tryParse(sub.qty);
    return '${q != null ? fmtQty(q) : sub.qty} ${sub.unitName}';
  }

  @override
  Widget build(BuildContext context) {
    final s = sub;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _C.border),
        boxShadow: [
          BoxShadow(
            color: _C.ink.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Icon + name/category + status badge ───────────────────
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _iconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(child: _iconWidget()),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.productName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _C.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (s.categoryName.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          s.categoryName,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _C.inkLight,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor.withOpacity(0.09),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _statusColor.withOpacity(0.25)),
                  ),
                  child: Text(
                    s.status,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _statusColor,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),
            const Divider(color: _C.border, height: 1),
            const SizedBox(height: 12),

            // ── Quantity | Slot | Interval ────────────────────────────
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Quantity',
                        style: TextStyle(fontSize: 10, color: _C.inkLight),
                      ),
                      Text(
                        _qtyText,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _C.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      const Text(
                        'Slot',
                        style: TextStyle(fontSize: 10, color: _C.inkLight),
                      ),
                      Text(
                        s.sessionLabel,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _C.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        'Interval',
                        style: TextStyle(fontSize: 10, color: _C.inkLight),
                      ),
                      Text(
                        s.orderIntervalName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _C.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ── Weekly / monthly schedule strip ───────────────────────
            if (s.orderIntervalId == 'OIID_0000003' &&
                s.dayOfWeek.isNotEmpty) ...[
              const SizedBox(height: 10),
              _scheduleStrip(
                icon: Icons.calendar_today_rounded,
                label: 'Every',
                value: s.dayOfWeek,
              ),
            ] else if (s.orderIntervalId == 'OIID_0000004' &&
                s.dateOfMonth.isNotEmpty) ...[
              const SizedBox(height: 10),
              _scheduleStrip(
                icon: Icons.event_rounded,
                label: 'On day',
                value: '${s.dateOfMonth} of every month',
              ),
            ],

            // ── Milk packet strip ─────────────────────────────────────
            if (_isMilk) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _packetStripBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _packetBadge('¼ Ltr', s.packetQuarter),
                    Container(
                      width: 1,
                      height: 30,
                      color: _packetColor.withOpacity(0.2),
                    ),
                    _packetBadge('½ Ltr', s.packetHalf),
                    Container(
                      width: 1,
                      height: 30,
                      color: _packetColor.withOpacity(0.2),
                    ),
                    _packetBadge('1 Ltr', s.packetFull),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _scheduleStrip({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _C.primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _C.primary.withOpacity(0.15)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 13, color: _C.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: _C.inkLight,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _C.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _packetBadge(String label, int count) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _packetColor,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: _packetColor.withOpacity(0.7),
          ),
        ),
      ],
    );
  }
}
