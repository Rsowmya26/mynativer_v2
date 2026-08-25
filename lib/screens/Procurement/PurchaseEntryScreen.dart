// lib/screens/purchase/PurchaseEntryScreen.dart
import 'dart:io';
import 'package:flutter/foundation.dart'; // kIsWeb
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/image_processor.dart';

/// Converts a raw exception into a short, human-friendly message.
String _friendlyError(Object e) {
  var msg = e.toString().replaceFirst('Exception: ', '').trim();
  final looksTechnical = RegExp(
    r'https?://|www\.|SocketException|FormatException|TimeoutException|HandshakeException|ClientException|Failed host lookup|Connection (refused|reset|closed)|errno|status code',
    caseSensitive: false,
  ).hasMatch(msg);
  if (msg.isEmpty || looksTechnical) {
    return 'Something went wrong. Please check your connection and try again.';
  }
  return msg;
}

/// Returns just the last 8 characters of a supplier/user id (e.g.
/// "TFMU_00004002" → "00004002"). Falls back to the raw id if it's
/// shorter than 8 characters. Mirrors the helper used on the Today's
/// Purchase List / Purchase Approver screens so the id reads the same
/// way everywhere it's shown to the user. Display-only — the full id is
/// still what's sent to the API.
String _shortSupplierId(String id) {
  if (id.isEmpty) return '—';
  return id.length <= 8 ? id : id.substring(id.length - 8);
}

/// Optional prefill data — e.g. when navigating here from a specific
/// "Add Purchase Entry" tap on a pending product card in the Today's
/// Purchase List (mirrors today_purchase_list.php's addPurchaseEntry()).
class PurchaseEntryPrefill {
  final String? purchaseDate;
  final String? purchaseSession; // 'AM' | 'PM'
  final String? categoryId;
  final String? categoryName;
  final String? productId;
  final String? productName;
  final String? supplierId;
  final String? supplierName;
  final String? unitId;
  final String? unitName;
  final String? quantity; // approved_qty
  final String? price;
  final String? rate;
  final String? purReqId;

  const PurchaseEntryPrefill({
    this.purchaseDate,
    this.purchaseSession,
    this.categoryId,
    this.categoryName,
    this.productId,
    this.productName,
    this.supplierId,
    this.supplierName,
    this.unitId,
    this.unitName,
    this.quantity,
    this.price,
    this.rate,
    this.purReqId,
  });
}

/// One "step" in the working flow — mirrors PurchaseActivity.kt's
/// PurchaseProductAdapter row: a single product picked for the current
/// supplier, with its own milk/qty fields, milk-can selection and up to
/// 3 product photos. Multiple of these accumulate as the user picks
/// products one by one; only one is shown on screen at a time, and the
/// whole set is submitted together after the final "Bill Image Upload" step.
class _PurchaseLineItem {
  final Map<String, dynamic> product;

  Map<String, dynamic>? milkCan;

  // Only set when this specific line item came from a "pending purchase"
  // prefill (Today's Purchase List → tap a pending product). Left null for
  // every other item — including any additional products the user adds
  // manually in the same submission — so each item's own pur_req_id (or
  // none) is sent, instead of one prefilled id being applied to everything.
  final String? purReqId;

  final TextEditingController qtyCtrl = TextEditingController();
  final TextEditingController priceCtrl = TextEditingController();
  final TextEditingController rateCtrl = TextEditingController();

  final TextEditingController canWeightCtrl = TextEditingController();
  final TextEditingController milkQtyCtrl = TextEditingController();
  final TextEditingController sampleBoxCtrl = TextEditingController();

  final List<XFile?> images = [null, null, null];
  // Server filename returned once an image has been processed and pushed
  // through the upload proxy — populated immediately after picking, not
  // deferred until the final Submit.
  final List<String?> uploadedImageNames = [null, null, null];
  final List<bool> uploadingImages = [false, false, false];

  // Lets us scroll straight to this item's card the moment it's added (from
  // either Recent Purchases or the product search dropdown) instead of
  // leaving the user to hunt for it further down the list.
  final GlobalKey cardKey = GlobalKey();

  // Tracks which non-milk field the user is actively typing in, so the
  // qty/rate/price auto-calculation knows which one to solve for.
  String _lastEdited = 'qty';

  // Guards against the auto-calc feedback loop: writing a computed value
  // into one controller fires that controller's own listener too, which
  // would otherwise immediately recompute and overwrite the field the user
  // is actually typing in (resetting its cursor and making it impossible
  // to type more than one digit). Set while _recalcPriceRate is writing a
  // controller programmatically; listeners skip their work while this is true.
  bool isSyncingCalc = false;

  _PurchaseLineItem(this.product, {this.purReqId});

  String get categoryId =>
      (product['category_id'] ?? product['product_category_id'] ?? '')
          .toString();
  String get categoryName =>
      (product['category_name'] ?? product['product_category_name'] ?? '')
          .toString();
  String get unitId => (product['unit_id'] ?? '').toString();
  String get unitName =>
      (product['unit'] ?? product['unit_name'] ?? '').toString();
  String get productId => (product['product_id'] ?? '').toString();
  String get productName =>
      (product['product_name'] ?? product['sub_category'] ?? '').toString();

  // Matches PurchaseProductAdapter.kt's layout-visibility check exactly:
  // `item.product_category_id == "PCID_00001"`.
  bool get isMilk => categoryId == 'PCID_00001';

  void dispose() {
    qtyCtrl.dispose();
    priceCtrl.dispose();
    rateCtrl.dispose();
    canWeightCtrl.dispose();
    milkQtyCtrl.dispose();
    sampleBoxCtrl.dispose();
  }
}

class PurchaseEntryScreen extends StatefulWidget {
  final PurchaseEntryPrefill? prefill;
  const PurchaseEntryScreen({super.key, this.prefill});

  @override
  State<PurchaseEntryScreen> createState() => _PurchaseEntryScreenState();
}

class _PurchaseEntryScreenState extends State<PurchaseEntryScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Procurement';

  @override
  String getAnalyticsPageName() => 'PurchaseEntry';

  // ── Palette (matches the rest of the app) ─────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF5F7FB);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);

  final ApiService _api = ApiService();
  final ImagePicker _picker = ImagePicker();

  bool _loadingLookups = true;
  bool _submitting = false;
  String? _loadError;

  // Lookup data. Mirrors PurchaseActivity.kt: _products is the FULL quick
  // store catalog fetched once (get_quick_store_product_list) — category and
  // unit ride along on each product record rather than being fetched or
  // picked separately.
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _suppliers = [];
  List<Map<String, dynamic>> _milkCans = [];

  // Selected supplier — one per working session, exactly like
  // PurchaseActivity.kt's selectedSupplierID/Name.
  Map<String, dynamic>? _selectedSupplier;

  // Products picked so far for this supplier. Mirrors
  // productAdapter.getAllProducts() in PurchaseActivity.kt.
  final List<_PurchaseLineItem> _items = [];

  // Recent products this supplier has been billed for before — fetched via
  // get_supplier_latest_products the moment a supplier is chosen, and shown
  // as tappable square cards so a repeat purchase can be re-added with one
  // tap instead of typing the product name again.
  List<Map<String, dynamic>> _recentPurchases = [];
  bool _loadingRecent = false;

  // false = the working list (add / edit / delete / reorder products).
  // true  = the read-only review screen (purchased list + bill images +
  // totals) shown after tapping Next, right before Submit.
  bool _reviewMode = false;

  DateTime _purchaseDate = DateTime.now();
  String _purchaseSession = _computeSession();

  // Mirrors PurchaseActivity.kt's loadDateNoon(): before 12:00 → AM, else PM.
  static String _computeSession() =>
      DateTime.now().hour < 12 ? 'AM' : 'PM';

  // Bill photos are shared across every product picked for this supplier —
  // mirrors PurchaseActivity.kt assigning billImageOneName/.../Three to
  // every item in the list at save time.
  final List<XFile?> _billImages = [null, null, null];
  final List<String?> _billUploadedNames = [null, null, null];
  final List<bool> _billUploading = [false, false, false];

  // Staff context for the ImageProcessor badge (Staff / ID / Time / Location
  // stamped onto every captured photo) — mirrors PackingScreen.dart.
  String _employeeId = '';
  String _employeeName = '';

  String _supplierQuery = '';

  @override
  void initState() {
    super.initState();
    final p = widget.prefill;
    if (p != null) {
      if (p.purchaseDate != null) {
        _purchaseDate = DateTime.tryParse(p.purchaseDate!) ?? _purchaseDate;
      }
      _purchaseSession = p.purchaseSession ?? _purchaseSession;
    }
    _loadEmployeeProfile();
    _loadLookups();
  }

  @override
  void dispose() {
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _loadEmployeeProfile() async {
    try {
      final profile = await _api.getEmployeeProfile();
      if (!mounted) return;
      setState(() {
        _employeeId = profile['employee_id'] ?? '';
        _employeeName = profile['name'] ?? '';
      });
    } catch (_) {
      // Non-fatal — ImageProcessor still stamps whatever it has.
    }
  }

  Future<void> _loadLookups() async {
    setState(() {
      _loadingLookups = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<List<Map<String, dynamic>>>([
        _api.getQuickStoreProductList(),
        _api.getPurchaseSuppliersList(),
        _api.getMilkCanList(),
      ]);
      _products = results[0];
      _suppliers = results[1];
      _milkCans = results[2];

      // Apply prefill selections now that lookup lists exist.
      final p = widget.prefill;
      if (p != null) {
        if (p.supplierId != null) {
          final match = _suppliers.firstWhere(
                (s) => s['user_id'].toString() == p.supplierId,
            orElse: () => <String, dynamic>{},
          );
          if (match.isNotEmpty) {
            _selectedSupplier = match;
            _loadRecentPurchases();
          }
        }
        if (p.productId != null) {
          final match = _products.firstWhere(
                (pr) => pr['product_id'].toString() == p.productId,
            orElse: () => <String, dynamic>{},
          );
          if (match.isNotEmpty) {
            _addProduct(
              match,
              silent: true,
              purReqId: p.purReqId,
              prefillQty: p.quantity,
              prefillRate: p.rate,
            );
          }
        }
      }
    } catch (e) {
      _loadError = _friendlyError(e);
    } finally {
      if (mounted) setState(() => _loadingLookups = false);
    }
  }

  // ── Adding / removing product lines ────────────────────────────────────
  // Mirrors PurchaseActivity.kt's productNameATV item-click listener: picking
  // a product from the search list immediately adds it as a new step, with
  // a duplicate check against products already queued for this supplier.
  void _addProduct(Map<String, dynamic> product,
      {bool silent = false,
      String? purReqId,
      String? prefillQty,
      String? prefillRate}) {
    if (_selectedSupplier == null) {
      if (!silent) _toast('Please select a supplier first');
      return;
    }
    final productId = (product['product_id'] ?? '').toString();
    final existing = _items.where((i) => i.productId == productId).toList();
    if (existing.isNotEmpty) {
      if (!silent) {
        _toast('This product is already added for the selected supplier');
      }
      _scrollToItem(existing.first);
      return;
    }
    late final _PurchaseLineItem item;
    setState(() {
      item = _PurchaseLineItem(product, purReqId: purReqId);
      if (item.isMilk) {
        // Auto-calculate milk quantity whenever the gross (can + milk)
        // weight changes — Milk Qty = Milk Total Weight − Milk Can Weight,
        // matching the "58 → 55.57" example against a 2.43kg 5-Ltr can.
        item.canWeightCtrl.addListener(() => _recalcMilkQty(item));
        if (prefillQty != null && prefillQty.trim().isNotEmpty) {
          item.milkQtyCtrl.text = prefillQty.trim();
        }
      } else {
        // Qty / Rate / Price live in one row and auto-solve for whichever
        // one wasn't just typed.
        item.qtyCtrl.addListener(() {
          if (item.isSyncingCalc) return;
          item._lastEdited = 'qty';
          _recalcPriceRate(item);
        });
        item.rateCtrl.addListener(() {
          if (item.isSyncingCalc) return;
          item._lastEdited = 'rate';
          _recalcPriceRate(item);
        });
        item.priceCtrl.addListener(() {
          if (item.isSyncingCalc) return;
          item._lastEdited = 'price';
          _recalcPriceRate(item);
        });

        // Qty / Rate / Price are left empty even when re-adding a product
        // from Recent Purchases — the user always enters fresh values for
        // the current purchase instead of inheriting the last one. The
        // exception is a Today's Purchase List prefill, which carries the
        // approved qty/rate from the pending request forward here so the
        // user isn't retyping numbers that were already agreed.
        if (prefillQty != null && prefillQty.trim().isNotEmpty) {
          item.qtyCtrl.text = prefillQty.trim();
        }
        if (prefillRate != null && prefillRate.trim().isNotEmpty) {
          item.rateCtrl.text = prefillRate.trim();
        }
      }
      _items.add(item);
    });
    // Jump straight to the card that was just added — whether it came from
    // Recent Purchases or the product search dropdown — instead of leaving
    // the user to scroll down and find it themselves.
    _scrollToItem(item);
  }

  void _scrollToItem(_PurchaseLineItem item) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = item.cardKey.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        alignment: 0.05,
      );
    });
  }

  void _recalcMilkQty(_PurchaseLineItem item) {
    final weight = double.tryParse(item.canWeightCtrl.text.trim());
    final canWeight =
    double.tryParse((item.milkCan?['milk_can_weight'] ?? '').toString());
    if (weight == null || canWeight == null) return;
    final qty = weight - canWeight;
    final text = qty > 0 ? qty.toStringAsFixed(2) : '0';
    if (item.milkQtyCtrl.text != text) {
      item.milkQtyCtrl.text = text;
    }
  }

  // Solves Price = Qty × Rate whenever Qty or Rate was just edited, or
  // Rate = Price ÷ Qty whenever Price was just edited (with Qty known).
  void _recalcPriceRate(_PurchaseLineItem item) {
    final qty = double.tryParse(item.qtyCtrl.text.trim());
    final rate = double.tryParse(item.rateCtrl.text.trim());
    final price = double.tryParse(item.priceCtrl.text.trim());

    item.isSyncingCalc = true;
    try {
      if (item._lastEdited == 'price') {
        if (qty != null && qty != 0 && price != null) {
          final computed = (price / qty).toStringAsFixed(2);
          if (item.rateCtrl.text != computed) item.rateCtrl.text = computed;
        }
      } else {
        if (qty != null && rate != null) {
          final computed = (qty * rate).toStringAsFixed(2);
          if (item.priceCtrl.text != computed) item.priceCtrl.text = computed;
        }
      }
    } finally {
      item.isSyncingCalc = false;
    }
  }

  void _removeItem(_PurchaseLineItem item) {
    setState(() {
      item.dispose();
      _items.remove(item);
    });
  }

  // Drag & drop reordering of the working product list — first, second,
  // etc. ReorderableListView reports the target index pre-removal, so the
  // usual "shift down by one" correction is needed when moving an item
  // further down the list.
  void _reorderItems(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _items.removeAt(oldIndex);
      _items.insert(newIndex, item);
    });
  }

  // Products under PCID_00001 (milk) are collected without a paper bill, so
  // the Bill Image Upload step only applies when at least one non-milk
  // product is in the queue for this supplier. A milk-only session submits
  // straight from its last product card instead.
  bool get _requiresBillImages => _items.any((i) => !i.isMilk);

  bool _validateItem(_PurchaseLineItem item) {
    if (item.isMilk) {
      if (item.milkCan == null) {
        _toast('Please select a milk can for ${item.productName}');
        return false;
      }
      if (item.milkQtyCtrl.text.trim().isEmpty) {
        _toast('Please enter the milk weight for ${item.productName}');
        return false;
      }
    } else {
      if (item.qtyCtrl.text.trim().isEmpty) {
        _toast('Please enter the quantity for ${item.productName}');
        return false;
      }
    }
    if (item.images.every((i) => i == null)) {
      _toast('Please capture at least one photo for ${item.productName}');
      return false;
    }
    return true;
  }

  // Validates every product in the working list, then switches to the
  // read-only Review screen (purchased list + bill images + totals). If any
  // item is missing required fields, that card is expanded and left on
  // screen so the user can see exactly what needs fixing.
  void _goToReview() {
    if (_selectedSupplier == null) {
      _toast('Please select a supplier');
      return;
    }
    if (_items.isEmpty) {
      _toast('Please add at least one product');
      return;
    }
    for (final item in _items) {
      if (!_validateItem(item)) {
        return;
      }
    }
    setState(() => _reviewMode = true);
  }

  void _backToEditing() => setState(() => _reviewMode = false);

  // ── Recent purchases (get_supplier_latest_products) ─────────────────────
  // Fetched the moment a supplier is chosen so their previously-billed
  // products can be re-added with a single tap, prefilled with last
  // qty/rate — mirrors the "Recent Purchase" cards on the Add Collection
  // screen.
  Future<void> _loadRecentPurchases() async {
    final supplierId = _selectedSupplier?['user_id']?.toString() ?? '';
    if (supplierId.isEmpty) {
      setState(() => _recentPurchases = []);
      return;
    }
    setState(() => _loadingRecent = true);
    try {
      final list = await _api.getSupplierLatestProducts(supplierId);
      if (!mounted) return;
      setState(() => _recentPurchases = list);
    } catch (_) {
      // Non-fatal — the manual product search still works without this.
      if (mounted) setState(() => _recentPurchases = []);
    } finally {
      if (mounted) setState(() => _loadingRecent = false);
    }
  }

  // ── Image capture ───────────────────────────────────────────────────────
  Future<void> _pickImage(
      List<XFile?> bucket,
      int index, {
        required List<String?> uploadedNames,
        required List<bool> uploading,
        required bool isBill,
        String productId = '',
      }) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: _white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: _accent),
              title: const Text('Take Photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: _accent),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 80,
      maxWidth: 1600,
    );
    if (picked == null) return;

    // Store the XFile as-is — File(picked.path) throws
    // "Unsupported operation: Platform._pathSeparator" on Flutter Web,
    // since dart:io.File isn't available there.
    setState(() {
      bucket[index] = picked;
      uploadedNames[index] = null;
      uploading[index] = true;
    });

    // Push the picture through the image proxy right away instead of
    // waiting for the final Submit — Submit then just reuses this name.
    final saved = await _uploadSingleImage(
      picked,
      isBill: isBill,
      productId: productId,
    );
    if (!mounted) return;
    setState(() {
      uploading[index] = false;
      uploadedNames[index] = saved;
    });
  }

  // Processes and uploads a single picked photo through the image proxy,
  // returning the server-assigned filename, or null if it failed (Submit
  // will retry it as a fallback so a flaky moment at pick-time can't lose
  // the photo).
  Future<String?> _uploadSingleImage(
      XFile xfile, {
        required bool isBill,
        String productId = '',
      }) async {
    try {
      final location = await ImageProcessor.getCurrentLocation();
      final timestamp = ImageProcessor.formatTimestamp(DateTime.now());
      final supplierId = _selectedSupplier?['user_id']?.toString() ?? 'UNKNOWN';
      final idPart = isBill ? '${supplierId}_Bill' : '${supplierId}_$productId';
      final rawBytes = await xfile.readAsBytes();
      final safeName = _safeXFileName(xfile);
      final result = await ImageProcessor.smartProcessBytes(
        bytes: rawBytes,
        originalName: safeName.isEmpty
            ? '${DateTime.now().millisecondsSinceEpoch}.jpg'
            : safeName,
        productId: idPart,
        staff: StaffDetails(
          employeeId: _employeeId,
          employeeName: _employeeName,
          timestamp: timestamp,
          location: location,
        ),
      );
      return await _api.uploadPurchaseImage(result.bytes, result.suggestedFileName);
    } catch (_) {
      return null;
    }
  }

  // Web's image_picker_for_web can hand back a raw JS `undefined` for
  // XFile.name when a photo comes from a camera-captured blob with no
  // real filename. That value slips past Dart's static `String` type at
  // the JS-interop boundary, so calling *any* String method on it
  // (isEmpty, trim, toString) throws "Cannot read properties of
  // undefined" at runtime. The only safe way to handle it is to never
  // call a method on the raw value outside a try/catch.
  String _safeXFileName(XFile xfile) {
    try {
      final name = xfile.name;
      if (name.isEmpty || name.trim().toLowerCase() == 'undefined') {
        return '';
      }
      return name;
    } catch (_) {
      return '';
    }
  }

  // ── Image processing + upload — mirrors PackingScreen.dart's
  // _uploadImage(): fetch GPS + timestamp, run ImageProcessor.smartProcess
  // (resize >1080px, JPEG convert, white bg, staff badge, quality 70), then
  // upload the processed bytes under ImageProcessor's suggested file name.
  Future<Map<String, String>> _uploadBucket(
      List<XFile?> bucket,
      List<String> keys, {
        required bool isBill,
        String productId = '',
        required String location,
        required String timestamp,
        List<String?>? preUploaded,
      }) async {
    final names = <String, String>{};
    final supplierId = _selectedSupplier?['user_id']?.toString() ?? 'UNKNOWN';
    final idPart = isBill ? '${supplierId}_Bill' : '${supplierId}_$productId';

    for (var i = 0; i < bucket.length; i++) {
      final xfile = bucket[i];
      if (xfile == null) continue;

      // Already pushed through the proxy at pick-time — reuse it instead
      // of uploading the same photo twice.
      final already = preUploaded != null ? preUploaded[i] : null;
      if (already != null) {
        names[keys[i]] = already;
        continue;
      }
      try {
        final rawBytes = await xfile.readAsBytes();
        final safeName = _safeXFileName(xfile);
        final result = await ImageProcessor.smartProcessBytes(
          bytes: rawBytes,
          originalName: safeName.isEmpty
              ? '${DateTime.now().millisecondsSinceEpoch}.jpg'
              : safeName,
          productId: idPart,
          staff: StaffDetails(
            employeeId: _employeeId,
            employeeName: _employeeName,
            timestamp: timestamp,
            location: location,
          ),
        );
        final saved = await _api.uploadPurchaseImage(
          result.bytes,
          result.suggestedFileName,
        );
        names[keys[i]] = saved;
      } catch (e) {
        // Mirrors PurchaseEntry.php: even if processing/upload fails, keep
        // an intended filename so the entry can be corrected later.
        names[keys[i]] = '${idPart}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      }
    }
    return names;
  }

  // ── Validation & submit ─────────────────────────────────────────────────
  bool _validate() {
    if (_selectedSupplier == null) {
      _toast('Please select a supplier');
      return false;
    }
    if (_items.isEmpty) {
      _toast('Please add at least one product');
      return false;
    }
    for (final item in _items) {
      if (!_validateItem(item)) return false;
    }
    // Bill photo is mandatory whenever a non-milk product is in the queue —
    // milk-only sessions have no paper bill, so this is skipped for them
    // (mirrors _requiresBillImages, which decides whether the upload
    // section is even shown on the Review screen).
    if (_requiresBillImages && _billImages.every((i) => i == null)) {
      _toast('Please attach at least one bill photo');
      return false;
    }
    return true;
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: _danger));
  }

  String _dbDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _nowFormatted() {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(n.day)}/${two(n.month)}/${n.year} ${two(n.hour)}:${two(n.minute)}:${two(n.second)}';
  }

  Future<void> _submit() async {
    if (!_validate()) return;

    setState(() => _submitting = true);
    try {
      // GPS + timestamp fetched once and reused for every photo in this
      // submission (avoids re-requesting location per image).
      final location = await ImageProcessor.getCurrentLocation();
      final timestamp = ImageProcessor.formatTimestamp(DateTime.now());

      // Bill photos are uploaded once and reused across every product line
      // for this supplier, mirroring PurchaseActivity.kt.
      final billNames = await _uploadBucket(
        _billImages,
        ['bill_image_one', 'bill_image_two', 'bill_image_three'],
        isBill: true,
        location: location,
        timestamp: timestamp,
        preUploaded: _billUploadedNames,
      );

      final effectiveDate = widget.prefill?.purchaseDate != null
          ? _purchaseDate
          : DateTime.now();
      final effectiveSession =
          widget.prefill?.purchaseSession ?? _computeSession();

      int successCount = 0;
      final failures = <String>[];

      for (final item in _items) {
        try {
          final productNames = await _uploadBucket(
            item.images,
            ['image_one_name', 'image_two_name', 'image_three_name'],
            isBill: false,
            productId: item.productId,
            location: location,
            timestamp: timestamp,
            preUploaded: item.uploadedImageNames,
          );

          final vcon = <String, dynamic>{
            'purchase_date': _dbDate(effectiveDate),
            'pur_req_id': item.purReqId ?? '',
            'supplier_id': _selectedSupplier!['user_id'].toString(),
            'supplier_name':
            '${_selectedSupplier!['first_name'] ?? ''} ${_selectedSupplier!['last_name'] ?? ''}'
                .trim(),
            'product_category_id': item.categoryId,
            'product_category_name': item.categoryName,
            'product_id': item.productId,
            'product_name': item.productName,
            'unit_id': item.unitId,
            'unit_name': item.unitName,
            'purchase_noon': effectiveSession,
            'created_at': _nowFormatted(),
            'is_approved': '0',
            if (item.isMilk) ...{
              'milk_can_id': item.milkCan!['milk_can_id'].toString(),
              'milk_can_name': item.milkCan!['milk_can_name'],
              'milk_can_weight':
              (item.milkCan!['milk_can_weight'] ?? '0').toString(),
              'milk_gross_weight': item.canWeightCtrl.text.trim().isEmpty
                  ? '0'
                  : item.canWeightCtrl.text.trim(),
              'milk_qty': item.milkQtyCtrl.text.trim(),
              'sample_box_number': item.sampleBoxCtrl.text.trim(),
              'degree': '0',
              'fat': '0',
              'snf': '0',
              'water_content': '0',
              'clr': '0',
              'item_qty': '0',
              'item_rate': '0',
              'item_purchase_price': '0',
            } else ...{
              'item_qty': item.qtyCtrl.text.trim(),
              'item_purchase_price': item.priceCtrl.text.trim().isEmpty
                  ? '0'
                  : item.priceCtrl.text.trim(),
              'item_rate': item.rateCtrl.text.trim().isEmpty
                  ? '0'
                  : item.rateCtrl.text.trim(),
              'milk_can_id': '',
              'milk_can_name': '',
              'milk_can_weight': '0',
              'milk_gross_weight': '0',
              'milk_qty': '0',
              'sample_box_number': '',
              'degree': '0',
              'fat': '0',
              'snf': '0',
              'water_content': '0',
              'clr': '0',
            },
            'image_one_name': productNames['image_one_name'] ?? '',
            'image_two_name': productNames['image_two_name'] ?? '',
            'image_three_name': productNames['image_three_name'] ?? '',
            'bill_image_one': billNames['bill_image_one'] ?? '',
            'bill_image_two': billNames['bill_image_two'] ?? '',
            'bill_image_three': billNames['bill_image_three'] ?? '',
          };

          final content = await _api.addPurchase(vcon);
          if (content['error'] == true) {
            failures.add(item.productName);
          } else {
            successCount++;
          }
        } catch (_) {
          failures.add(item.productName);
        }
      }

      if (!mounted) return;

      final message = failures.isEmpty
          ? '$successCount Purchase(s) added successfully!'
          : '$successCount added, ${failures.length} failed (${failures.join(', ')})';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: failures.isEmpty ? _success : _danger,
        ),
      );

      if (failures.isEmpty) {
        Navigator.pop(context, true); // caller should refresh the list
      } else {
        // Keep only the failed items around so the user can retry them,
        // matching the spirit of PurchaseActivity.kt's local-DB retry queue.
        setState(() {
          _items.removeWhere((i) => !failures.contains(i.productName));
          _reviewMode = false;
        });
      }
    } catch (e) {
      _toast(_friendlyError(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ── UI ───────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        foregroundColor: _ink,
        elevation: 0,
        title: const Text(
          'Purchase Entry',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: _loadingLookups
          ? const Center(child: CircularProgressIndicator(color: _accent))
          : _loadError != null
          ? _buildLoadError()
          : _buildForm(),
    );
  }

  Widget _buildLoadError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: _danger, size: 40),
            const SizedBox(height: 12),
            Text(
              _loadError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _inkLight),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadLookups,
              style: ElevatedButton.styleFrom(backgroundColor: _accent),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  // The main flow: Purchase Details (supplier + product search) plus Recent
  // Purchase cards stay pinned at the top so more products can be queued at
  // any time. Below that, every product picked so far is shown as a card in
  // a single vertical list — add, edit (expand/collapse), delete, or
  // drag-and-drop reorder — instead of one product shown at a time. Next
  // validates the whole list and switches to the read-only Review screen
  // (purchased list + bill images + totals) with Back / Submit.
  Widget _buildForm() {
    return Column(
      children: [
        Expanded(
          child: _reviewMode ? _buildReviewList() : _buildEditList(),
        ),
        if (_items.isNotEmpty) _bottomBar(),
      ],
    );
  }

  Widget _buildEditList() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: _sectionCard(
            children: [
              _label('Choose Supplier'),
              _supplierAutocomplete(),
              if (_selectedSupplier != null) ...[
                const SizedBox(height: 14),
                _addProductButton(),
              ],
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              _recentPurchasesInlineSection(),
              if (_items.isEmpty)
                _emptyProductsHint()
              else
                _itemsListSection(),
            ],
          ),
        ),
      ],
    );
  }

  // ── Recent Purchases — inline, on the main screen ────────────────────────
  // Shown as soon as a supplier is picked (get_supplier_latest_products), as
  // a compact horizontal-scrolling row rather than a full grid so it doesn't
  // crowd out the working product list below it. Hidden again the moment the
  // first product is added — the working list below takes over that role,
  // and the sheet's own Recent Purchases row still covers repeat buys.
  Widget _recentPurchasesInlineSection() {
    if (_selectedSupplier == null) return const SizedBox.shrink();
    if (_items.isNotEmpty) return const SizedBox.shrink();
    if (_loadingRecent) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 16),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: _accent),
          ),
        ),
      );
    }
    if (_recentPurchases.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: _sectionCard(
        title: 'Recent Purchases',
        icon: Icons.history_rounded,
        children: [
          Stack(
            children: [
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _recentPurchases.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, index) => _compactRecentPurchaseCard(
                    _recentPurchases[index],
                  ),
                ),
              ),
              _scrollFadeEdge(_white),
            ],
          ),
        ],
      ),
    );
  }

  // Small 72px-wide chip used for Recent Purchases both inline on the main
  // screen and inside the Add Product sheet — compact enough that Recent
  // Purchases doesn't dominate either surface.
  // Soft fade over the right edge of a horizontal-scrolling row, layered on
  // top so a partially-visible next card reads as "more to scroll" instead
  // of a card getting abruptly clipped by the container edge. `bg` must
  // match whatever the row sits on (card white in both current usages).
  Widget _scrollFadeEdge(Color bg) {
    return Positioned(
      right: 0,
      top: 0,
      bottom: 0,
      child: IgnorePointer(
        child: Container(
          width: 22,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [bg.withOpacity(0), bg],
            ),
          ),
        ),
      ),
    );
  }

  Widget _compactRecentPurchaseCard(Map<String, dynamic> product,
      {VoidCallback? onTap}) {
    final productId = (product['product_id'] ?? '').toString();
    final productName = (product['product_name'] ?? '').toString();
    final categoryId = (product['category_id'] ?? '').toString();
    final alreadyAdded = _items.any((i) => i.productId == productId);
    return GestureDetector(
      onTap: onTap ?? () => _addProduct(product),
      child: Container(
        width: 72,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: alreadyAdded ? _accentSoft : _surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: alreadyAdded ? _accent : _border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  _categoryIcon(categoryId, size: 26),
                  if (alreadyAdded)
                    Positioned(
                      right: -3,
                      top: -3,
                      child: Container(
                        width: 13,
                        height: 13,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _success,
                          shape: BoxShape.circle,
                          border: Border.all(color: _white, width: 1.2),
                        ),
                        child: const Icon(
                          Icons.check,
                          size: 7,
                          color: _white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              productName.isEmpty ? '—' : productName,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyProductsHint() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          const Icon(Icons.inventory_2_outlined, color: _inkLighter, size: 36),
          const SizedBox(height: 10),
          Text(
            _selectedSupplier == null
                ? 'Choose a supplier, then tap Add Product to begin.'
                : 'Tap Add Product above to begin.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _inkLight, fontSize: 13),
          ),
        ],
      ),
    );
  }

  // ── Add Product entry point ──────────────────────────────────────────────
  // Sits right under Choose Supplier once a supplier is picked. Tapping it
  // opens the Add Product bottom sheet instead of showing an always-visible
  // search field + Recent Purchases grid inline in the card.
  Widget _addProductButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: _openAddProductSheet,
        icon: const Icon(Icons.add_rounded, size: 20, color: _white),
        label: const Text(
          'Add Product',
          style: TextStyle(fontWeight: FontWeight.w600, color: _white),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: _accent,
          foregroundColor: _white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  // Bottom sheet opened from "+ Add Product": a compact Recent Purchases row
  // (get_supplier_latest_products), shown for the whole session whenever the
  // search box is empty, plus a live product search below it. Picking a
  // product either way adds it and closes the sheet immediately.
  void _openAddProductSheet() {
    if (_selectedSupplier == null) {
      _toast('Please select a supplier first');
      return;
    }
    String query = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final filtered = _filterOptions(
              _products,
              query,
              (p) => (p['product_name'] ?? p['sub_category'] ?? '').toString(),
            ).toList();
            final showRecent = query.isEmpty && _recentPurchases.isNotEmpty;
            return DraggableScrollableSheet(
              initialChildSize: 0.75,
              minChildSize: 0.4,
              maxChildSize: 0.95,
              expand: false,
              builder: (context, scrollController) {
                return Container(
                  decoration: const BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 6),
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: _border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
                        child: Row(
                          children: [
                            const Text(
                              'Add Product',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: _ink,
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.close, color: _inkLight),
                              onPressed: () => Navigator.pop(sheetCtx),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: TextField(
                          autofocus: true,
                          onChanged: (v) => setSheetState(() => query = v),
                          style: const TextStyle(color: _ink, fontSize: 14),
                          cursorColor: _accent,
                          decoration: _fieldDecoration().copyWith(
                            hintText: 'Search product by name',
                            hintStyle: const TextStyle(
                              color: _inkLighter,
                              fontSize: 13,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 20,
                              color: _accent,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          children: [
                            if (_loadingRecent && query.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 16),
                                child: Center(
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: _accent,
                                    ),
                                  ),
                                ),
                              ),
                            if (showRecent) ...[
                              _sheetSectionLabel('Recent Purchases'),
                              const SizedBox(height: 10),
                              Stack(
                                children: [
                                  SizedBox(
                                    height: 92,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: _recentPurchases.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(width: 10),
                                      itemBuilder: (context, index) =>
                                          _compactRecentPurchaseCard(
                                        _recentPurchases[index],
                                        onTap: () {
                                          _addProduct(_recentPurchases[index]);
                                          Navigator.pop(sheetCtx);
                                        },
                                      ),
                                    ),
                                  ),
                                  _scrollFadeEdge(_white),
                                ],
                              ),
                              const SizedBox(height: 20),
                            ],
                            _sheetSectionLabel(
                              query.isEmpty ? 'All Products' : 'Search Results',
                            ),
                            const SizedBox(height: 10),
                            if (filtered.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 20,
                                ),
                                child: Center(
                                  child: Text(
                                    'No matches found',
                                    style: const TextStyle(
                                      color: _inkLight,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              )
                            else
                              ...filtered.map(
                                (p) => _productListTile(p, sheetCtx),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _sheetSectionLabel(String text) => Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: _inkLight,
          letterSpacing: 0.2,
        ),
      );

  // One row in the "All Products" / "Search Results" list inside the Add
  // Product sheet — a simple tap target rather than the square Recent
  // Purchases card, since this list can run long once it's the full catalog.
  Widget _productListTile(Map<String, dynamic> product, BuildContext sheetCtx) {
    final productName =
        (product['product_name'] ?? product['sub_category'] ?? '').toString();
    final categoryId =
        (product['category_id'] ?? product['product_category_id'] ?? '')
            .toString();
    final productId = (product['product_id'] ?? '').toString();
    final alreadyAdded = _items.any((i) => i.productId == productId);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          _addProduct(product);
          Navigator.pop(sheetCtx);
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: alreadyAdded ? _accentSoft : _surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: alreadyAdded ? _accent : _border),
          ),
          child: Row(
            children: [
              _categoryIcon(categoryId, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  productName.isEmpty ? '—' : productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                ),
              ),
              if (alreadyAdded)
                const Icon(Icons.check_circle_rounded,
                    color: _success, size: 18)
              else
                const Icon(Icons.chevron_right_rounded,
                    color: _inkLighter, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  // Category icon — same Material-icon-by-category_id mapping used on the
  // Add Collection screen's ledger rows, instead of fetching a remote
  // proxy image. Falls back to a generic inventory icon for anything
  // unmapped.
  static const Map<String, IconData> _categoryIconById = {
    'PCID_00001': Icons.local_drink_rounded, // Milk
    'PCID_00002': Icons.grass_rounded, // Vegetables
    'PCID_00003': Icons.scatter_plot_rounded, // Pulses and Spices
    'PCID_00004': Icons.water_drop_rounded, // Oils
    'PCID_00005': Icons.eco_rounded, // Dry Fruits and Nuts
    'PCID_00006': Icons.apple_rounded, // Fruits
    'PCID_00007': Icons.rice_bowl_rounded, // Rice and Millets
    'PCID_00008': Icons.kebab_dining_rounded, // Non Veg
    'PCID_00009': Icons.yard_rounded, // Micro Greens
    'PCID_00010': Icons.grain_rounded, // Millets
    'PCID_00011': Icons.rice_bowl_rounded, // Traditional Rice
    'PCID_00013': Icons.soup_kitchen_rounded, // Homemade Thokku
    'PCID_00014': Icons.dinner_dining_rounded, // Homemade
    'PCID_00015': Icons.blender_rounded, // Batter
    'PCID_00016': Icons.yard_rounded, // Greens
    'PCID_00017': Icons.ramen_dining_rounded, // Instant Food
    'PCID_00018': Icons.pets_rounded, // Feed
    'PCID_00019': Icons.bakery_dining_rounded, // Flours
    'PCID_00020': Icons.icecream_rounded, // Dairy
    'PCID_00021': Icons.local_fire_department_rounded, // Spice
    'PCID_00022': Icons.inventory_2_rounded, // Packaged Essentials
    'PCID_00023': Icons.cake_rounded, // Chocolate
    'PCID_00024': Icons.local_drink_rounded, // Sample Milk
    'PCID_00025': Icons.card_giftcard_rounded, // Package
  };

  Widget _categoryIcon(String categoryId, {double size = 32}) {
    final iconData = _categoryIconById[categoryId] ?? Icons.shopping_bag_rounded;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _accentSoft,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(iconData, color: _accent, size: size * 0.56),
    );
  }

  // ── Working product list — add / edit / delete / reorder ────────────────
  Widget _itemsListSection() {
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorder: _reorderItems,
      itemCount: _items.length,
      itemBuilder: (context, index) {
        final item = _items[index];
        return Padding(
          key: item.cardKey,
          padding: const EdgeInsets.only(bottom: 12),
          child: _itemCard(index, item),
        );
      },
    );
  }

  Widget _itemCard(int index, _PurchaseLineItem item) {
    // The card is always expanded — no collapse/expand toggle. Long-pressing
    // anywhere on the card starts a drag to reorder, instead of a dedicated
    // drag-handle icon, so normal taps on buttons/fields inside still work.
    return ReorderableDelayedDragStartListener(
      index: index,
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: _accentSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${index + 1}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.productName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        Text(
                          item.isMilk
                              ? 'Milk'
                              : (item.categoryName.isEmpty
                              ? '—'
                              : item.categoryName),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _removeItem(item),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _danger),
                      ),
                      child: const Icon(
                        Icons.close,
                        color: _danger,
                        size: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Divider(color: _border, height: 1),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Product Category',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _inkLight,
                              ),
                            ),
                            Text(
                              item.categoryName.isEmpty
                                  ? '—'
                                  : item.categoryName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'Unit',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _inkLight,
                              ),
                            ),
                            Text(
                              item.unitName.isEmpty ? '—' : item.unitName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (item.isMilk)
                    ..._milkFields(item)
                  else
                    ..._nonMilkFields(item),
                  const SizedBox(height: 14),
                  _label('Product Photos'),
                  _imageRow(
                    item.images,
                    item.uploadedImageNames,
                    item.uploadingImages,
                    isBill: false,
                    productId: item.productId,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Bottom action bar ─────────────────────────────────────────────────────
  Widget _bottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: _white,
        border: const Border(top: BorderSide(color: _border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Text(
              _reviewMode
                  ? 'Review & Submit'
                  : '${_items.length} product${_items.length == 1 ? '' : 's'} added',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _inkLight,
              ),
            ),
            const Spacer(),
            if (_reviewMode) ...[
              OutlinedButton(
                onPressed: _submitting ? null : _backToEditing,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _accent,
                  side: const BorderSide(color: _accent),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Back'),
              ),
              const SizedBox(width: 10),
            ],
            SizedBox(
              height: 44,
              child: ElevatedButton(
                onPressed: _submitting
                    ? null
                    : (_reviewMode ? _submit : _goToReview),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: _white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                ),
                child: _submitting
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: _white,
                  ),
                )
                    : Text(
                  _reviewMode ? 'Submit' : 'Next',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Review screen ─────────────────────────────────────────────────────────
  // Read-only purchased list (Non-Milk: product/qty/rate/amount, Milk:
  // product/qty/rate) + bill image upload + totals, shown after Next and
  // right before Submit.
  Widget _buildReviewList() {
    final nonMilkItems = _items.where((i) => !i.isMilk).toList();
    final milkItems = _items.where((i) => i.isMilk).toList();
    final totalAmount = nonMilkItems.fold<double>(
      0,
          (sum, i) => sum + (double.tryParse(i.priceCtrl.text.trim()) ?? 0),
    );
    final totalQty = nonMilkItems.fold<double>(
      0,
          (sum, i) => sum + (double.tryParse(i.qtyCtrl.text.trim()) ?? 0),
    ) +
        milkItems.fold<double>(
          0,
              (sum, i) => sum + (double.tryParse(i.milkQtyCtrl.text.trim()) ?? 0),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (nonMilkItems.isNotEmpty)
          _sectionCard(
            title: 'Purchased Products',
            icon: Icons.shopping_basket_outlined,
            children: [
              _reviewTable(
                headers: const ['Product', 'Qty', 'Rate', 'Amount'],
                flexes: const [4, 2, 3, 3],
                rightAlign: const [false, true, true, true],
                gapBeforeIndex: 3,
                leadingWidth: 22,
                leadingHeader: 'S.No',
                leadingValues: [
                  for (var r = 0; r < nonMilkItems.length; r++) '${r + 1}',
                ],
                rows: [
                  for (var r = 0; r < nonMilkItems.length; r++)
                    [
                      nonMilkItems[r].productName,
                      nonMilkItems[r].qtyCtrl.text.trim().isEmpty
                          ? '—'
                          : nonMilkItems[r].qtyCtrl.text.trim(),
                      _formatMoney(nonMilkItems[r].rateCtrl.text.trim()),
                      _formatMoney(nonMilkItems[r].priceCtrl.text.trim()),
                    ],
                ],
              ),
            ],
          ),
        if (nonMilkItems.isNotEmpty && milkItems.isNotEmpty)
          const SizedBox(height: 16),
        if (milkItems.isNotEmpty)
          _sectionCard(
            title: 'Milk',
            icon: Icons.water_drop_outlined,
            children: [
              _reviewTable(
                headers: const ['Product', 'Qty', 'Rate'],
                flexes: const [3, 1, 1],
                rightAlign: const [false, true, true],
                rows: milkItems
                    .map(
                      (i) => [
                    i.productName,
                    i.milkQtyCtrl.text.trim().isEmpty
                        ? '—'
                        : i.milkQtyCtrl.text.trim(),
                    '—', // Milk purchases don't carry a rate in this flow.
                  ],
                )
                    .toList(),
              ),
            ],
          ),
        const SizedBox(height: 16),
        if (_requiresBillImages) ...[
          _sectionCard(
            title: 'Upload Bill Images *',
            icon: Icons.receipt_long_outlined,
            children: [
              _imageRow(_billImages, _billUploadedNames, _billUploading, isBill: true),
            ],
          ),
          const SizedBox(height: 16),
        ],
        _sectionCard(
          title: 'Summary',
          icon: Icons.summarize_outlined,
          children: [
            _summaryRow('Total Items', '${_items.length}'),
            const SizedBox(height: 8),
            _summaryRow('Total Qty', totalQty.toStringAsFixed(2)),
            const SizedBox(height: 8),
            _summaryRow('Total Amount', _formatMoney(totalAmount.toStringAsFixed(2))),
          ],
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: _inkLight,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: _accent,
          ),
        ),
      ],
    );
  }

  // Formats a numeric string with Indian-style thousands separators (e.g.
  // "123456.5" → "1,23,456.50") for Rate/Amount display. Non-numeric or
  // empty input passes through unchanged (rendered as "—" upstream).
  String _formatMoney(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '—';
    final value = double.tryParse(trimmed);
    if (value == null) return trimmed;
    final isNegative = value < 0;
    final fixed = value.abs().toStringAsFixed(2);
    final dotIndex = fixed.indexOf('.');
    final intPart = fixed.substring(0, dotIndex);
    final decPart = fixed.substring(dotIndex + 1);
    return '${isNegative ? '-' : ''}${_indianGrouping(intPart)}.$decPart';
  }

  String _indianGrouping(String intPart) {
    if (intPart.length <= 3) return intPart;
    final last3 = intPart.substring(intPart.length - 3);
    var remaining = intPart.substring(0, intPart.length - 3);
    final groups = <String>[];
    while (remaining.length > 2) {
      groups.insert(0, remaining.substring(remaining.length - 2));
      remaining = remaining.substring(0, remaining.length - 2);
    }
    if (remaining.isNotEmpty) groups.insert(0, remaining);
    return '${groups.join(',')},$last3';
  }

  Widget _reviewTable({
    required List<String> headers,
    required List<int> flexes,
    required List<List<String>> rows,
    List<bool>? rightAlign,
    int? gapBeforeIndex,
    double? leadingWidth,
    String? leadingHeader,
    List<String>? leadingValues,
  }) {
    Widget cell(String text, int flex, {bool isHeader = false, bool alignRight = false}) {
      return Expanded(
        flex: flex,
        child: Text(
          text,
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
          textAlign: alignRight ? TextAlign.right : TextAlign.left,
          style: isHeader
              ? const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: _inkLight,
          )
              : const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: _ink,
          ),
        ),
      );
    }

    List<Widget> rowCells(
        List<String> values, {
          required bool isHeader,
          String? leading,
        }) {
      final widgets = <Widget>[];
      if (leadingWidth != null) {
        widgets.add(
          SizedBox(
            width: leadingWidth,
            child: Text(
              leading ?? '',
              overflow: TextOverflow.ellipsis,
              style: isHeader
                  ? const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _inkLight,
              )
                  : const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
          ),
        );
        widgets.add(const SizedBox(width: 8));
      }
      for (var c = 0; c < values.length; c++) {
        if (gapBeforeIndex != null && c == gapBeforeIndex) {
          widgets.add(const SizedBox(width: 14));
        }
        widgets.add(cell(
          values[c],
          flexes[c],
          isHeader: isHeader,
          alignRight: rightAlign != null && c < rightAlign.length && rightAlign[c],
        ));
      }
      return widgets;
    }

    return Column(
      children: [
        Row(
          children: rowCells(
            headers,
            isHeader: true,
            leading: leadingHeader,
          ),
        ),
        const SizedBox(height: 8),
        Divider(color: _border, height: 1),
        const SizedBox(height: 4),
        for (var r = 0; r < rows.length; r++) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: rowCells(
                rows[r],
                isHeader: false,
                leading: leadingValues != null && r < leadingValues.length
                    ? leadingValues[r]
                    : null,
              ),
            ),
          ),
          if (r != rows.length - 1) Divider(color: _border, height: 1),
        ],
      ],
    );
  }

  // Quantity, Rate and Price sit in a single row, each with its own label
  // directly above it; whichever two are filled in solve for the third
  // automatically. Price gets a bit more room than Qty/Rate since it's
  // usually the largest computed value (Qty × Rate).
  List<Widget> _nonMilkFields(_PurchaseLineItem item) {
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Qty *'),
                TextFormField(
                  controller: item.qtyCtrl,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontSize: 13),
                  decoration: _numberFieldDecoration(),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Rate *'),
                TextFormField(
                  controller: item.rateCtrl,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontSize: 13),
                  decoration: _numberFieldDecoration(),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Price *'),
                TextFormField(
                  controller: item.priceCtrl,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontSize: 13),
                  decoration: _numberFieldDecoration(),
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  // Layout matches the reference screenshots: Milk Can + Milk Total Weight
  // on one row, Milk Qty (auto-calculated, read-only) + Sample Box Number
  // on the next.
  List<Widget> _milkFields(_PurchaseLineItem item) {
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Milk Can'),
                _milkCanDropdown(item),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Milk Total Weight'),
                TextFormField(
                  controller: item.canWeightCtrl,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  decoration: _fieldDecoration(),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Milk Qty'),
                TextFormField(
                  controller: item.milkQtyCtrl,
                  readOnly: true,
                  keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
                  decoration:
                  _fieldDecoration().copyWith(fillColor: _accentSoft),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Sample Box Number'),
                TextFormField(
                  controller: item.sampleBoxCtrl,
                  decoration: _fieldDecoration(),
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  Widget _milkCanDropdown(_PurchaseLineItem item) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<Map<String, dynamic>>(
          value: item.milkCan,
          isExpanded: true,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _accent),
          dropdownColor: _white,
          borderRadius: BorderRadius.circular(12),
          style: const TextStyle(fontSize: 13, color: _ink),
          items: _milkCans
              .map(
                (m) => DropdownMenuItem(
              value: m,
              child: Text(
                '${m['milk_can_name']}',
                style: const TextStyle(fontSize: 13, color: _ink),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
              .toList(),
          onChanged: (v) => setState(() {
            item.milkCan = v;
            _recalcMilkQty(item);
          }),
        ),
      ),
    );
  }

  Widget _sectionCard({
    String? title,
    IconData? icon,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Icon(icon, color: _accent, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: _ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          ...children,
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: _inkLight,
      ),
    ),
  );

  InputDecoration _fieldDecoration() {
    return InputDecoration(
      filled: true,
      fillColor: _surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 12,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _accent, width: 1.4),
      ),
    );
  }

  // Tighter horizontal padding for the narrow Qty/Rate/Price columns — the
  // default 12px padding on each side left too little room for the text
  // itself, clipping trailing digits on larger computed values.
  InputDecoration _numberFieldDecoration() {
    return _fieldDecoration().copyWith(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 12,
      ),
    );
  }

  // Filters an autocomplete option list the same way MyAutoCompleteAdapter's
  // default ArrayAdapter filtering behaves in PurchaseActivity.kt: a
  // case-insensitive substring match against the visible label.
  Iterable<Map<String, dynamic>> _filterOptions(
      List<Map<String, dynamic>> source,
      String query,
      String Function(Map<String, dynamic>) label,
      ) {
    if (query.isEmpty) return source;
    final q = query.toLowerCase();
    return source.where((o) => label(o).toLowerCase().contains(q));
  }

  // Plain inline type-ahead — no bottom sheet/modal. Matches PurchaseActivity.kt's
  // supplierATV AutoCompleteTextView: type to filter, tap a suggestion to select.
  Widget _supplierAutocomplete() {
    String label(Map<String, dynamic> s) =>
        '${_shortSupplierId((s['user_id'] ?? '').toString())} - ${s['first_name'] ?? ''} ${s['last_name'] ?? ''}'
            .trim();
    return LayoutBuilder(
      builder: (context, constraints) {
        return Autocomplete<Map<String, dynamic>>(
          displayStringForOption: label,
          optionsBuilder: (v) {
            _supplierQuery = v.text;
            return _filterOptions(_suppliers, v.text, label);
          },
          onSelected: (s) => setState(() {
            _selectedSupplier = s;
            _recentPurchases = [];
            _loadRecentPurchases();
          }),
          optionsViewBuilder: (context, onSelected, options) =>
              _dropdownOptionsView(
                width: constraints.maxWidth,
                options: options.toList(),
                labelOf: label,
                icon: Icons.storefront_outlined,
                query: _supplierQuery,
                onSelected: onSelected,
              ),
          fieldViewBuilder: (context, controller, focusNode, onSubmit) {
            if (_selectedSupplier != null && controller.text.isEmpty) {
              controller.text = label(_selectedSupplier!);
            }
            return TextFormField(
              controller: controller,
              focusNode: focusNode,
              style: const TextStyle(color: _ink, fontSize: 14),
              cursorColor: _accent,
              decoration: _fieldDecoration().copyWith(
                hintText: 'Search supplier by name or ID',
                hintStyle: const TextStyle(color: _inkLighter, fontSize: 13),
                prefixIcon: const Icon(
                  Icons.storefront_outlined,
                  size: 20,
                  color: _accent,
                ),
                suffixIcon: controller.text.isEmpty
                    ? null
                    : IconButton(
                  icon: const Icon(Icons.close, size: 18, color: _inkLight),
                  onPressed: () => setState(() {
                    controller.clear();
                    _selectedSupplier = null;
                    _recentPurchases = [];
                  }),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Shared blue/white styled overlay for both the supplier and product
  // autocomplete fields — replaces the plain default Material dropdown so
  // every "pick from a list" moment in this screen looks and feels the same.
  // The portion of each label matching the current query is highlighted in
  // the app's accent blue, making it obvious at a glance why an option
  // matched what was typed.
  Widget _dropdownOptionsView({
    required double width,
    required List<Map<String, dynamic>> options,
    required String Function(Map<String, dynamic>) labelOf,
    required IconData icon,
    required String query,
    required AutocompleteOnSelected<Map<String, dynamic>> onSelected,
  }) {
    return Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 6,
        shadowColor: _accent.withOpacity(0.18),
        borderRadius: BorderRadius.circular(12),
        color: _white,
        child: Container(
          width: width,
          constraints: const BoxConstraints(maxHeight: 260),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _accentSoft, width: 1.2),
          ),
          child: options.isEmpty
              ? Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.search_off, size: 16, color: _inkLighter),
                const SizedBox(width: 8),
                Text(
                  'No matches found',
                  style: const TextStyle(color: _inkLight, fontSize: 13),
                ),
              ],
            ),
          )
              : ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 4),
            shrinkWrap: true,
            itemCount: options.length,
            separatorBuilder: (_, __) =>
                Divider(height: 1, color: _border),
            itemBuilder: (context, index) {
              final option = options[index];
              return InkWell(
                onTap: () => onSelected(option),
                hoverColor: _accentSoft,
                splashColor: _accentSoft,
                highlightColor: _accentSoft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: _accentSoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(icon, size: 14, color: _accent),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _highlightedLabel(labelOf(option), query),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // Bolds and colors the portion of an option's label that matches what the
  // user typed, so the "why did this show up" is obvious at a glance.
  Widget _highlightedLabel(String text, String query) {
    if (query.isEmpty) {
      return Text(
        text,
        style: const TextStyle(fontSize: 13.5, color: _ink),
        overflow: TextOverflow.ellipsis,
      );
    }
    final start = text.toLowerCase().indexOf(query.toLowerCase());
    if (start < 0) {
      return Text(
        text,
        style: const TextStyle(fontSize: 13.5, color: _ink),
        overflow: TextOverflow.ellipsis,
      );
    }
    final end = start + query.length;
    return RichText(
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: const TextStyle(fontSize: 13.5, color: _ink),
        children: [
          TextSpan(text: text.substring(0, start)),
          TextSpan(
            text: text.substring(start, end),
            style: const TextStyle(fontWeight: FontWeight.w800, color: _accent),
          ),
          TextSpan(text: text.substring(end)),
        ],
      ),
    );
  }

  Widget _imageRow(
      List<XFile?> bucket,
      List<String?> uploadedNames,
      List<bool> uploading, {
        required bool isBill,
        String productId = '',
      }) {
    return Row(
      children: List.generate(3, (i) {
        final xfile = bucket[i];
        // On web, XFile.path is an object URL (needs NetworkImage);
        // on mobile it's a real file path (needs FileImage). Constructing
        // File() on web throws "Unsupported operation: Platform._pathSeparator".
        final ImageProvider? preview = xfile == null
            ? null
            : (kIsWeb ? NetworkImage(xfile.path) : FileImage(File(xfile.path)))
        as ImageProvider?;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i < 2 ? 10 : 0),
            child: GestureDetector(
              onTap: () {
                if (xfile == null) {
                  _pickImage(
                    bucket,
                    i,
                    uploadedNames: uploadedNames,
                    uploading: uploading,
                    isBill: isBill,
                    productId: productId,
                  );
                } else {
                  _previewImage(
                    xfile,
                    onRemove: () => setState(() {
                      bucket[i] = null;
                      uploadedNames[i] = null;
                    }),
                    onReplace: () => _pickImage(
                      bucket,
                      i,
                      uploadedNames: uploadedNames,
                      uploading: uploading,
                      isBill: isBill,
                      productId: productId,
                    ),
                  );
                }
              },
              child: AspectRatio(
                aspectRatio: 1,
                child: Container(
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: xfile != null ? _accent : _border,
                      style: BorderStyle.solid,
                    ),
                    image: preview != null
                        ? DecorationImage(
                      image: preview,
                      fit: BoxFit.cover,
                    )
                        : null,
                  ),
                  child: xfile == null
                      ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isBill
                            ? Icons.receipt_long_outlined
                            : Icons.camera_alt_outlined,
                        color: _accent,
                        size: 22,
                      ),
                    ],
                  )
                      : Stack(
                    children: [
                      if (uploading[i])
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black38,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      // Tiny "tap to preview" affordance, bottom-left, so
                      // it doesn't compete with the remove (×) button.
                      Positioned(
                        left: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            color: Colors.black45,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.zoom_in_rounded,
                            color: _white,
                            size: 12,
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.topRight,
                        child: GestureDetector(
                          onTap: () => setState(() {
                            bucket[i] = null;
                            uploadedNames[i] = null;
                          }),
                          child: Container(
                            margin: const EdgeInsets.all(4),
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              color: _white,
                              size: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  // Full-size preview for an already-picked photo, with the option to
  // replace it (re-open the picker) or remove it outright — tapping the
  // thumbnail no longer silently jumps straight into "pick a new photo".
  void _previewImage(
      XFile xfile, {
        required VoidCallback onRemove,
        required VoidCallback onReplace,
      }) {
    final ImageProvider provider = kIsWeb
        ? NetworkImage(xfile.path) as ImageProvider
        : FileImage(File(xfile.path));
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.6,
                ),
                child: Image(image: provider, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(dialogCtx);
                    onReplace();
                  },
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Replace'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _white,
                    side: const BorderSide(color: _white),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(dialogCtx);
                    onRemove();
                  },
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Remove'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _danger,
                    foregroundColor: _white,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  style: TextButton.styleFrom(foregroundColor: _white),
                  child: const Text('Close'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}