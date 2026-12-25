// lib/screens/add_product_form.dart
import 'dart:typed_data';
import 'dart:ui' show instantiateImageCodec;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import 'AllProductScreen.dart';
import 'add_product_models.dart';
import 'product_audio_player.dart';
import 'png_upload_guard.dart';
import 'product_icon_slots.dart';
import 'package:url_launcher/url_launcher.dart';

// ─── Design tokens ──────────────────────────────────────────────────────────────
const Color _aBg = Color(0xFFF5F6FA);
const Color _aWhite = Color(0xFFFFFFFF);
const Color _aCard = Color(0xFFFFFFFF);
const Color _aBorder = Color(0xFFE8ECF2);
const Color _aInk = Color(0xFF0F1724);
const Color _aSub = Color(0xFF7A849A);
const Color _aPrimary = Color(0xFF2563EB);
const Color _aPrimaryDark = Color(0xFF1D4ED8);
const Color _aSuccess = Color(0xFF10B981);
const Color _aDanger = Color(0xFFEF4444);
const Color _aWarning = Color(0xFFF59E0B);
const Color _aInfo = Color(0xFF3B82F6);
const Color _aGray = Color(0xFF6B7280);
const Color _aGrayLight = Color(0xFFE5E7EB);
const double _aRadius = 12.0;

String _fmtDate(String? raw) {
  final s = raw?.trim() ?? '';
  if (s.isEmpty) return '-';
  final parsed = DateTime.tryParse(s);
  if (parsed == null) return s;
  return DateFormat('dd MMM yyyy').format(parsed);
}

String _fmtTime12(String? raw) {
  final s = raw?.trim() ?? '';
  if (s.isEmpty) return '-';
  try {
    final parts = s.split(':');
    final h = int.parse(parts[0]);
    final m = parts.length > 1 ? int.parse(parts[1]) : 0;
    return DateFormat('hh:mm a').format(DateTime(2000, 1, 1, h, m));
  } catch (_) {
    return s;
  }
}

class AddProductForm extends StatefulWidget {
  final QSProduct? qsProduct;
  final ExistingProduct? existingProduct;
  final List<Cat> categories;
  final List<Unit> units;
  final List<Area> areas;
  final VoidCallback onSuccess;
  final VoidCallback onCancel;

  /// Called after a saved price is hidden or its App Listing is changed.
  final VoidCallback? onPriceChanged;
  final String mode;

  // When true, this form was opened from the Banner Management screen
  // (tapping a banner card to view/edit its linked product). In this
  // context, the user gets access to all 3 tabs (Product, Pricing, Banner),
  // the form opens directly on the Banner tab, and the Product + Pricing
  // tabs are shown read-only so only the Banner tab can actually be edited.
  final bool openedFromBanner;

  /// Logged-in employee, sent as staff_id / staff_name with each price.
  final Map<String, dynamic>? employee;

  const AddProductForm({
    super.key,
    this.employee,
    this.onPriceChanged,
    this.qsProduct,
    this.existingProduct,
    required this.categories,
    required this.units,
    required this.areas,
    required this.onSuccess,
    required this.onCancel,
    this.mode = 'bottomsheet',
    this.openedFromBanner = false,
  });

  @override
  State<AddProductForm> createState() => _AddProductFormState();
}

class _AddProductFormState extends State<AddProductForm>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();

  // ── Form state ──────────────────────────────────────────────────────
  bool _submitting = false;
  String? _formError;
  bool _isEditing = false;
  ExistingProduct? _editingOriginal;

  // ── Read-only mode ──────────────────────────────────────────────────
  // The form is only locked when opened from the Banner Management screen
  // (widget.openedFromBanner) — there, Product + Pricing are view-only and
  // only the Banner tab is editable. Otherwise everything is editable.
  bool get _isReadOnly => widget.openedFromBanner;

  // ── Saved price actions (update_product_listing) ──────────────────
  final Set<String> _hiddenSpuIds = {};
  final Set<String> _hiddenOfferIds = {};

  /// Saved Deals, without the ones deleted in this session.
  /// Saved Offer prices, with this session's hide / App Listing changes.
  List<OfferPrice> get _savedOffers => [
    for (final d in _editingOriginal?.allOfferPrices ?? const <OfferPrice>[])
      if (!_hiddenOfferIds.contains(d.offerId))
        _offerAppOverrides.containsKey(d.offerId)
            ? d.withAppListing(_offerAppOverrides[d.offerId]!)
            : d,
  ];
  final Map<String, bool> _appOverrides = {};
  final Map<String, bool> _offerAppOverrides = {};
  final Set<String> _busySpuIds = {};

  /// Saved Regular prices, with this session's hide / App Listing changes.
  List<SpuPrice> get _savedSpu => [
    for (final s in _editingOriginal?.allSpuPrices ?? const <SpuPrice>[])
      if (!_hiddenSpuIds.contains(s.spuId))
        _appOverrides.containsKey(s.spuId)
            ? s.withAppListing(_appOverrides[s.spuId]!)
            : s,
  ];

  Future<bool> _updateListing(
    String spuId,
    Map<String, dynamic> change, {
    bool isOffer = false, // true → [spuId] actually holds the offer_id
  }) async {
    setState(() => _busySpuIds.add(spuId));
    var ok = false;
    String message;
    try {
      final data = await _api.callApi(
        requestTag: 'update_product_listing',
        vcon: {isOffer ? 'offer_id' : 'spu_id': spuId, ...change},
      );
      final c = data['content'] is Map ? data['content'] : data;
      ok = c['error'] != true;
      message = c['message']?.toString() ?? '';
      if (message.isEmpty) {
        message = ok ? 'Price updated' : 'Could not update the price';
      }
      if (ok && mounted) {
        // Other overlapping prices the server removed from the App.
        final auto = c['auto_unlisted'];
        if (auto is List) {
          for (final a in auto.whereType<Map>()) {
            final sid = a['spu_id']?.toString() ?? '';
            final oid = a['offer_id']?.toString() ?? '';
            if (sid.isNotEmpty) _setAppFlag(sid, false);
            if (oid.isNotEmpty) _offerAppOverrides[oid] = false;
          }
        }
      }
    } catch (e) {
      message = 'Could not update the price: $e';
    }
    if (!mounted) return ok;
    setState(() => _busySpuIds.remove(spuId));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
    return ok;
  }

  void _setAppFlag(String spuId, bool value) {
    if (spuId.isEmpty) return;
    _appOverrides[spuId] = value;
    for (final e in _spuEntries.where((e) => e.spuId == spuId)) {
      e.isAppListing = value;
      e.markSaved();
    }
  }

  /// Re-loads the product from `get_product_details` so the saved price cards
  /// show exactly what the server has (App Listing flags, deleted prices ...).
  /// Only the saved-price data is replaced - fields the user is typing in the
  /// form are left alone.
  Future<void> _refreshProductDetails() async {
    final id = _editingOriginal?.id ?? '';
    if (id.isEmpty) return;
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_details',
        vcon: {'product_id': id},
      );
      final content = data['content'];
      if (content == null ||
          content['error'] == true ||
          content['product'] is! Map) {
        return;
      }
      final fresh = listProductToExisting(
        ListProduct.fromJson(
          Map<String, dynamic>.from(content['product'] as Map),
        ),
      );
      if (!mounted) return;
      setState(() {
        _editingOriginal = fresh;
        // the server data is now the truth → drop the local tick overrides
        _appOverrides.clear();
        _offerAppOverrides.clear();
        for (final e in _spuEntries) {
          if (!e.isExisting) continue;
          for (final s in fresh.allSpuPrices) {
            if (s.spuId == e.spuId) {
              e.isAppListing = s.isAppListing;
              e.markSaved();
              break;
            }
          }
        }
      });
    } catch (_) {
      // keep the local state; the list screen is still refreshed below
    }
  }

  /// After an App Listing change or a delete: reload this product's details,
  /// then refresh the parent list.
  Future<void> _afterPriceChange() async {
    await _refreshProductDetails();
    widget.onPriceChanged?.call();
  }

  /// Only one price (Regular OR Offer) is on the App. The backend un-lists
  /// the others when one is ticked, so mirror that on screen.
  void _unlistOthersFromApp({String? keepSpuId, String? keepOfferId}) {
    for (final s in _savedSpu) {
      if (s.isAppListing && s.spuId != keepSpuId) _setAppFlag(s.spuId, false);
    }
    for (final d in _savedOffers) {
      if (d.isAppListing && d.offerId != keepOfferId) {
        _offerAppOverrides[d.offerId] = false;
      }
    }
  }

  /// App Listing tick on a saved Offer card (no type field - Offers have none).
  Future<void> _toggleSavedOfferAppListing(String offerId, bool value) async {
    final ok = await _updateListing(offerId, {
      'is_app_listing': value,
    }, isOffer: true);
    if (!ok || !mounted) return;
    setState(() {
      _offerAppOverrides[offerId] = value;
      if (value) _unlistOthersFromApp(keepOfferId: offerId);
    });
    await _afterPriceChange();
  }

  /// App Listing tick on a SAVED Regular price. Only the flag is sent
  /// (update_product_listing) - the price, dates and type are never re-sent,
  /// so the duplicate-price check cannot fire. Type is chosen only when a
  /// NEW Regular price is added.
  Future<void> _toggleSavedAppListing(String spuId, bool value) async {
    final ok = await _updateListing(spuId, {'is_app_listing': value});
    if (!ok || !mounted) return;
    setState(() {
      _setAppFlag(spuId, value);
      if (value) _unlistOthersFromApp(keepSpuId: spuId);
    });
    await _afterPriceChange();
  }

  Future<void> _hideSavedPrice(String spuId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Delete this price?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete', style: TextStyle(color: _aDanger)),
              ),
            ],
          ),
    );
    if (confirm != true || !mounted) return;
    final ok = await _updateListing(spuId, {'hide': true});
    if (!ok || !mounted) return;
    final removed = _spuEntries.where((e) => e.spuId == spuId).toList();
    setState(() {
      _hiddenSpuIds.add(spuId);
      _appOverrides.remove(spuId);
      _spuEntries.removeWhere((e) => e.spuId == spuId);
      // No Regular price left → back to "No Price" (unless a new card is open).
      if (_priceUpdateType == 'spu' &&
          _savedSpu.isEmpty &&
          _spuEntries.isEmpty) {
        _priceUpdateType = _savedDealCount > 0 ? 'offer' : 'No';
      }
      // Still on Regular with a free slot but nothing to type into → open a
      // fresh card, so "Add another price" / Deal / No Price are re-evaluated
      // from the current prices (this is the "refresh").
      _ensureSpuEntry();
    });
    // dispose after the frame so the removed card's text fields are gone first
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final e in removed) {
        e.dispose();
      }
    });
    await _afterPriceChange();
  }

  Future<void> _hideSavedOffer(String offerId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Delete this deal?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete', style: TextStyle(color: _aDanger)),
              ),
            ],
          ),
    );
    if (confirm != true || !mounted) return;
    final ok = await _updateListing(offerId, {'hide': true}, isOffer: true);
    if (!ok || !mounted) return;
    setState(() {
      _hiddenOfferIds.add(offerId);
      // The deal fields were filled from the deleted deal → clear them.
      if (_savedOffers.isEmpty) {
        _offerPriceCtrl.clear();
        _mrpPriceCtrl.clear();
        _discountPriceCtrl.clear();
        _discountPercentageCtrl.clear();
        final now = DateTime.now();
        final fmt = DateFormat('yyyy-MM-dd');
        _startDate = fmt.format(now);
        _endDate = fmt.format(now.add(const Duration(days: 15)));
      }
      // No Deal left → leave the Deal type (same idea as deleting the last
      // Regular price), so Add / Deal / No Price are re-evaluated.
      if (_priceUpdateType == 'offer' && _savedOffers.isEmpty) {
        _priceUpdateType = _savedSpu.isNotEmpty ? 'spu' : 'No';
        if (_priceUpdateType == 'No') {
          _isAppListing = false;
          _isInternalListing = false;
        }
      }
      _ensureSpuEntry();
    });
    await _afterPriceChange();
  }

  // Edit Product: the API only returns spu_price / offer_price when that price
  // is active for today's date, so if either exists the pricing is locked.
  bool get _hasActivePriceToday {
    final o = _editingOriginal;
    // The listing API now returns every price (spu_prices / offer_prices) and
    // the edit form lets you add more, so the lock only applies to the old
    // single-price response.
    return _isEditing &&
        o != null &&
        o.spuPrices.isEmpty &&
        o.offerPrices.isEmpty &&
        (o.spuPrice != null || o.offerPrice != null);
  }

  bool get _isPriceReadOnly => widget.openedFromBanner || _hasActivePriceToday;

  // Edit Product → "Regular" prices can be added as a LIST. Every price in the
  // list carries its own App Listing / Internal Listing flags
  // (request: vcon.spu_prices[] = {..., is_app_listing, is_internal_listing}).
  // Add Product, Deal prices and the banner view keep the single-price form.
  bool get _multiPriceMode =>
      _isEditing && !widget.openedFromBanner && !_hasActivePriceToday;
  bool get _usesPerPriceListing => _multiPriceMode && _priceUpdateType == 'spu';

  // ── Price-type rules (Edit Product) ───────────────────────────────────────
  //  • Regular: max 2 prices.   • Deal: max 1 price.
  //  • 2 Regular prices  → Deal + No Price disabled, "Add another price" hidden.
  //  • 1 Regular price   → Deal enabled, "Add another price" shown, No Price
  //                        disabled.
  //  • Any saved Regular / Deal price → No Price disabled.
  int get _savedRegularCount => _savedSpu.where((x) => !x.isRejected).length;
  int get _savedDealCount => _savedOffers.where((x) => !x.isRejected).length;

  /// Regular prices currently on the form (or saved, when the list isn't open).
  /// = saved prices that are still alive (deleted ones are excluded) + NEW
  /// cards that are open on the form. Used by "Add another price" AND by the
  /// Deal / No Price disabling, so they always agree after a delete.
  int get _regularPriceCount =>
      _savedRegularCount + _spuEntries.where((e) => !e.isExisting).length;

  // ── App Listing rule (Edit Product) ───────────────────────────────────────
  // Only ONE price of the product may be listed on the App - Regular OR Deal:
  //  • a saved/new Regular price on the App  → no Deal on the App
  //  • a Deal on the App                      → no Regular price on the App
  //  • 2 Regular prices                       → only one of them on the App
  // Rejected prices don't count (same as the other price rules).
  int get _savedDealOnAppCount =>
      _savedOffers.where((d) => !d.isRejected && d.isAppListing).length;

  /// Saved Regular prices on the App. When the price list is open the cards
  /// carry the live (editable) flags, so those are counted instead.
  int get _savedRegularOnAppCount =>
      _savedSpu.where((x) => !x.isRejected && x.isAppListing).length;

  String get _msgOnlyOneApp => 'Only one price can be App listed.';

  /// Why App Listing can't be ticked right now (null = allowed).
  /// [entry] = the Regular price card; null = the single Deal form.
  String? _appListingBlockReason({_SpuPriceEntry? entry}) {
    if (!_multiPriceMode || _editingOriginal == null) return null;
    if (entry != null) {
      if (_savedDealOnAppCount > 0) {
        return '$_msgOnlyOneApp A Deal price is already on the App.';
      }
      for (final e in _spuEntries) {
        if (!identical(e, entry) && e.isAppListing) {
          return '$_msgOnlyOneApp Untick it on the other Regular price first.';
        }
      }
      // saved Regular prices that are not shown as cards in the list
      final shown = _spuEntries.map((e) => e.spuId).toSet();
      final hidden = _savedSpu.any(
        (x) => !x.isRejected && x.isAppListing && !shown.contains(x.spuId),
      );
      if (hidden) {
        return '$_msgOnlyOneApp A saved Regular price is already on the App.';
      }
      return null;
    }
    // new Deal
    if (_savedRegularOnAppCount > 0) {
      return '$_msgOnlyOneApp A Regular price is already on the App. '
          'Untick it under Regular first.';
    }
    return null;
  }

  /// Save-time check (the checkboxes already block most cases).
  String? _validateAppListing() {
    if (!_multiPriceMode || _editingOriginal == null) return null;
    if (_priceUpdateType == 'spu' && _usesPerPriceListing) {
      final n = _spuEntries.where((e) => e.isAppListing).length;
      if (n > 1) {
        return 'Only one Regular price can be App listed. '
            'Untick App Listing on the other price.';
      }
      if (n >= 1 && _savedDealOnAppCount > 0) {
        return 'A Deal price is already on the App, so a Regular price '
            'cannot be App listed.';
      }
    } else if (_priceUpdateType == 'offer' && !_savedDealHidesFields) {
      if (_isAppListing && _savedRegularOnAppCount > 0) {
        return 'A Regular price is already on the App, so the Deal '
            'cannot be App listed.';
      }
    }
    return null;
  }

  // ── Live-price lock (Edit Product) ────────────────────────────────────────
  // A saved Regular / Deal price whose validity range covers "now" is live,
  // so it can't be edited (price, dates, times and listing flags).
  bool _inValidity(
    String from,
    String to, {
    String fromTime = '00:00:00',
    String toTime = '23:59:59',
  }) {
    final start = DateTime.tryParse('${from.trim()} ${fromTime.trim()}');
    final end = DateTime.tryParse('${to.trim()} ${toTime.trim()}');
    if (start == null || end == null) return false;
    final now = DateTime.now();
    return !now.isBefore(start) && !now.isAfter(end);
  }

  /// The saved Deal shown in the form is live right now → locked.
  bool get _isDealLocked {
    final o = _editingOriginal;
    if (!_multiPriceMode || o == null) return false;
    // the form only loads the saved deal when it is the product's price type
    if (o.spuPrice != null || o.offerPrice == null) return false;
    final d = o.offerPrice!;
    if (_hiddenOfferIds.contains(d.offerId)) return false; // deleted
    if (d.isRejected || d.isPending) return false;
    return _inValidity(
      d.fromDate,
      d.toDate,
      fromTime: d.fromTime,
      toTime: d.toTime,
    );
  }

  /// Price-type options that can't be picked right now (edit mode only).
  Set<String> get _disabledPriceTypes {
    if (!_multiPriceMode) return const {};
    final off = <String>{};
    if (_regularPriceCount >= 2) off.add('offer'); // Regular is full
    // Saved prices (or a 2nd card being added) lock No Price; the empty card
    // that opens by itself on a no-price product does not.
    if (_savedRegularCount >= 1 ||
        _savedDealCount >= 1 ||
        _spuEntries.length >= 2) {
      off.add('No');
    }
    return off;
  }

  // ── Step navigation ──────────────────────────────────────────────────────
  int _formStep = 0;

  // Step keys drive everything (labels, icons, subtitle, body).
  // Product + Pricing are always shown (for add and edit). Banner is only
  // shown while editing an existing product (nothing to attach a banner to
  // when creating a new one).
  //
  // When opened from the Banner Management screen, all 3 tabs are always
  // shown — Product + Pricing are read-only there, only Banner is editable.
  List<String> get _formStepKeys {
    if (widget.openedFromBanner) return const ['product', 'pricing', 'banner'];
    // Edit mode: Pricing first, then Product, then Media (Audio, Video and
    // Banner are combined into ONE 'media' tab).
    if (_isEditing) return const ['pricing', 'product', 'media'];
    // Add mode keeps the original order.
    return const ['product', 'pricing', 'media'];
  }

  List<String> get _formSteps =>
      _formStepKeys.map((k) {
        switch (k) {
          case 'product':
            return 'Product';
          case 'pricing':
            return 'Pricing';
          case 'media':
            return _isEditing ? 'Media' : 'Audio & Video';
          case 'banner':
            return 'Banner';
          default:
            return '';
        }
      }).toList();
  late final AnimationController _anim;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  final ScrollController _scrollCtrl = ScrollController();

  // ── Form controllers ──────────────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _tamilNameCtrl;
  late final TextEditingController _aliasNameCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _qsQtyCtrl;
  late final TextEditingController _minPriceCtrl;
  late final TextEditingController _maxPriceCtrl;

  late final TextEditingController _marketPriceCtrl;
  late final TextEditingController _pmnPriceCtrl;
  late final TextEditingController _nativerPriceCtrl;
  late final TextEditingController _offerPriceCtrl;
  late final TextEditingController _mrpPriceCtrl;
  late final TextEditingController _discountPriceCtrl;
  late final TextEditingController _discountPercentageCtrl;

  // ── Form data ──────────────────────────────────────────────────────────
  QSProduct? _qsProduct;
  String? _categoryId;
  String? _categoryName;
  String? _unitId;
  String? _unitName;
  String? _areaId;
  String? _areaName;
  String _type = 'Regular';
  // 0 = none, 1 = stock dependent listing, 2 = stock independent listing
  int _preorder = 0;
  bool _isInternalListing = true; // ticked by default
  bool _isAppListing = false;

  // Price fields
  final List<_SpuPriceEntry> _spuEntries = []; // edit mode, Regular prices
  String _priceUpdateType = 'spu';
  String _spuFromDate = '';
  String _spuToDate = '';
  String _marketPrice = '';
  String _pmnPrice = '';
  String _nativerPrice = '';
  String _startDate = '';
  String _startTime = '00:00:00';
  String _endDate = '';
  String _endTime = '23:59:59';
  String _mrpPrice = '';
  String _offerPriceVal = '';
  String _discountPrice = '';
  String _discountPercentage = '';

  // ── Icon (frontend-only staging) ────────────────────────────────────────
  // Up to 4 icons: index 0 = Icon 1 (PID.png), 1 = Icon 2 (PID_2.png) ...
  // Saved icon file names of the product being edited (`product_image`).
  // null = unknown (add mode / API did not send it).
  List<String>? _imageFiles;
  // Original file name of each picked icon (sent as-is; the backend decides
  // the icon number, so no PID_2 / PID_3 naming is done in the app).
  final List<String> _iconNames = List<String>.filled(kMaxProductIcons, '');
  final List<Uint8List?> _iconSlots = List<Uint8List?>.filled(
    kMaxProductIcons,
    null,
  );
  bool get _hasPickedIcon => _iconSlots.any((b) => b != null);
  Uint8List? get _firstIconBytes {
    for (final b in _iconSlots) {
      if (b != null) return b;
    }
    return null;
  }

  // ── Audio (single) + Videos (multiple URLs) — staged until Save ──────────
  static const int _maxAudioBytes = 15 * 1024 * 1024; // 15 MB
  Uint8List? _audioBytes; // newly picked audio (not yet uploaded)
  String? _audioFileName;
  String _existingAudioUrl = ''; // already saved on server (edit mode)
  List<String> _existingAudioUrls = []; // ALL saved audios (edit mode)
  bool _audioRemoved = false; // user removed the saved audio
  List<String> _videoUrls = [];
  List<String> _originalVideoUrls = [];
  final TextEditingController _videoCtrl = TextEditingController();
  String? _videoError;

  // ── Unit conversion mapping ─────────────────────────────────────────────
  static const Map<String, List<String>> _unitConversions = {
    'UID_00001': ['UID_00001', 'UID_00005'],
    'UID_00002': ['UID_00002', 'UID_00003'],
    'UID_00003': ['UID_00002', 'UID_00003'],
    'UID_00004': ['UID_00004'],
    'UID_00005': ['UID_00001', 'UID_00005'],
  };

  @override
  void initState() {
    super.initState();
    _qsProduct = widget.qsProduct;
    _isEditing = widget.existingProduct != null;

    _initControllers();
    _initAnimations();
    _initDates();

    if (_isEditing) {
      _loadExistingProduct(widget.existingProduct!);
    } else if (_qsProduct != null) {
      _prefillFromQSProduct(_qsProduct!);
    }

    // Opened from the Banner Management screen — land directly on the
    // Banner tab instead of the default first (Product) tab.
    if (widget.openedFromBanner) {
      final bannerIndex = _formStepKeys.indexOf('banner');
      if (bannerIndex != -1) _formStep = bannerIndex;
    }
  }

  void _initControllers() {
    _nameCtrl = TextEditingController();
    _displayNameCtrl = TextEditingController();
    _tamilNameCtrl = TextEditingController();
    _aliasNameCtrl = TextEditingController();
    _descriptionCtrl = TextEditingController();
    _qtyCtrl = TextEditingController();
    _qsQtyCtrl = TextEditingController();
    _minPriceCtrl = TextEditingController();
    _maxPriceCtrl = TextEditingController();

    _marketPriceCtrl = TextEditingController(text: _marketPrice);
    _pmnPriceCtrl = TextEditingController(text: _pmnPrice);
    _nativerPriceCtrl = TextEditingController(text: _nativerPrice);
    _offerPriceCtrl = TextEditingController(text: _offerPriceVal);
    _mrpPriceCtrl = TextEditingController(text: _mrpPrice);
    _discountPriceCtrl = TextEditingController(text: _discountPrice);
    _discountPercentageCtrl = TextEditingController(text: _discountPercentage);

    _marketPriceCtrl.addListener(() => _marketPrice = _marketPriceCtrl.text);
    _pmnPriceCtrl.addListener(() => _pmnPrice = _pmnPriceCtrl.text);
    _nativerPriceCtrl.addListener(() => _nativerPrice = _nativerPriceCtrl.text);
    _offerPriceCtrl.addListener(() {
      _offerPriceVal = _offerPriceCtrl.text;
      _calculateOfferDiscount();
    });
    _mrpPriceCtrl.addListener(() {
      _mrpPrice = _mrpPriceCtrl.text;
      _calculateOfferDiscount();
    });
    _displayNameCtrl.addListener(() => setState(() {}));
    _qtyCtrl.addListener(_calculateQsQty);
  }

  void _initAnimations() {
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _fade = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0.04, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward();
  }

  void _initDates() {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    // Default validity window: today -> 15 days from today
    final defaultEnd = DateTime.now().add(const Duration(days: 15));
    _spuFromDate = today;
    _spuToDate = DateFormat('yyyy-MM-dd').format(defaultEnd);
    _startDate = today;
    _endDate = DateFormat('yyyy-MM-dd').format(defaultEnd);
  }

  void _prefillFromQSProduct(QSProduct product) {
    _nameCtrl.text = '';
    _displayNameCtrl.text = '';
    _tamilNameCtrl.text = '';
    _aliasNameCtrl.text = '';
    _descriptionCtrl.text = '';

    _categoryId = product.categoryId.isNotEmpty ? product.categoryId : null;
    _categoryName = product.categoryId.isNotEmpty ? product.categoryName : null;

    final unit = widget.units.firstWhere(
      (u) => u.id == product.unitId,
      orElse: () => Unit(id: '', name: ''),
    );
    _unitId = unit.id.isNotEmpty ? unit.id : null;
    _unitName = unit.id.isNotEmpty ? unit.name : null;

    _areaId = null;
    _areaName = null;
    _qtyCtrl.text = '';
    _qsQtyCtrl.text = '';
  }

  void _loadExistingProduct(ExistingProduct p) {
    _editingOriginal = p;
    _imageFiles = p.imageFiles == null ? null : List<String>.of(p.imageFiles!);
    _nameCtrl.text = p.name;
    _displayNameCtrl.text = p.displayName;
    _tamilNameCtrl.text = p.tamilName ?? '';
    _aliasNameCtrl.text = p.aliasName ?? '';
    _descriptionCtrl.text = p.description;

    _qtyCtrl.text =
        p.qty == p.qty.truncateToDouble()
            ? p.qty.toStringAsFixed(0)
            : p.qty.toStringAsFixed(3);
    _qsQtyCtrl.text = p.qsQty.toStringAsFixed(3);

    _categoryId =
        p.categoryId.isNotEmpty ? p.categoryId : _qsProduct?.categoryId;
    _categoryName =
        p.categoryName.isNotEmpty ? p.categoryName : _qsProduct?.categoryName;

    final unit = widget.units.firstWhere(
      (u) => u.id == p.unitId,
      orElse: () => Unit(id: p.unitId, name: p.unit),
    );
    _unitId = unit.id.isNotEmpty ? unit.id : null;
    _unitName =
        unit.id.isNotEmpty ? unit.name : (p.unit.isNotEmpty ? p.unit : null);

    _areaId = p.areaId.isNotEmpty ? p.areaId : null;
    _areaName = p.area.isNotEmpty ? p.area : null;
    _type = p.type.isNotEmpty ? p.type : 'Regular';
    _preorder = p.preorder;
    _isInternalListing = p.isInternalListing;
    _isAppListing = p.isAppListing;
    _minPriceCtrl.text = p.minPrice != null ? _trimNum(p.minPrice!) : '';
    _maxPriceCtrl.text = p.maxPrice != null ? _trimNum(p.maxPrice!) : '';

    if (p.spuPrice != null) {
      _priceUpdateType = 'spu';
      if (p.spuPrice!.type.isNotEmpty) _type = p.spuPrice!.type;
      _marketPrice = p.spuPrice!.marketPrice.toStringAsFixed(2);
      _pmnPrice = p.spuPrice!.pmnPrice.toStringAsFixed(2);
      _nativerPrice = p.spuPrice!.nativerPrice.toStringAsFixed(2);
      _spuFromDate = _safeDateOrDefault(p.spuPrice!.fromDate, _spuFromDate);
      _spuToDate = _safeDateOrDefault(p.spuPrice!.toDate, _spuToDate);
    } else if (p.offerPrice != null) {
      _priceUpdateType = 'offer';
      _mrpPrice = p.offerPrice!.mrpPrice.toStringAsFixed(2);
      _offerPriceVal = p.offerPrice!.offerPrice.toStringAsFixed(2);
      _discountPrice = p.offerPrice!.discountPrice.toStringAsFixed(2);
      _discountPercentage = p.offerPrice!.discountPercentage.toStringAsFixed(2);
      _startDate = _safeDateOrDefault(p.offerPrice!.fromDate, _startDate);
      _endDate = _safeDateOrDefault(p.offerPrice!.toDate, _endDate);
      _startTime = p.offerPrice!.fromTime;
      _endTime = p.offerPrice!.toTime;
    } else {
      _priceUpdateType = 'No';
    }

    _marketPriceCtrl.text = _marketPrice;
    _pmnPriceCtrl.text = _pmnPrice;
    _nativerPriceCtrl.text = _nativerPrice;
    _offerPriceCtrl.text = _offerPriceVal;
    _mrpPriceCtrl.text = _mrpPrice;
    _discountPriceCtrl.text = _discountPrice;
    _discountPercentageCtrl.text = _discountPercentage;

    for (int i = 0; i < _iconSlots.length; i++) {
      _iconSlots[i] = null;
      _iconNames[i] = '';
    }

    _existingAudioUrls =
        p.audioUrls.isNotEmpty
            ? List<String>.from(p.audioUrls)
            : (p.audioUrl.isNotEmpty ? [p.audioUrl] : <String>[]);
    _existingAudioUrl =
        _existingAudioUrls.isNotEmpty ? _existingAudioUrls.last : '';
    _audioBytes = null;
    _audioFileName = null;
    _audioRemoved = false;
    _videoUrls = List<String>.from(p.videoUrls);
    _originalVideoUrls = List<String>.from(p.videoUrls);

    _loadExistingSpuEntries(p);
    _ensureSpuEntry();
  }

  // ─── Multiple Regular prices (edit mode) ─────────────────────────────────────
  _SpuPriceEntry _newSpuEntry() {
    final now = DateTime.now();
    final fmt = DateFormat('yyyy-MM-dd');
    return _SpuPriceEntry(
      type: _type,
      fromDate: fmt.format(now),
      toDate: fmt.format(now.add(const Duration(days: 15))),
      // the first price starts with the product's current listing flags
      isAppListing:
          _spuEntries.isEmpty &&
          _isAppListing &&
          _savedDealOnAppCount == 0 &&
          _savedRegularOnAppCount == 0,
      isInternalListing: true, // every new price starts with Internal ticked
    );
  }

  // Existing prices of the product → one card each (rejected ones are skipped).
  void _loadExistingSpuEntries(ExistingProduct p) {
    if (!_usesPerPriceListing) return;
    for (final e in _spuEntries) {
      e.dispose();
    }
    _spuEntries.clear();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    for (final s in p.spuPrices) {
      if (s.isRejected) continue;
      final e = _SpuPriceEntry(
        type: s.type.isNotEmpty ? s.type : _type,
        spuId: s.spuId,
        status: s.status,
        staffName: s.staffName,
        fromDate: _safeDateOrDefault(s.fromDate, today),
        toDate: _safeDateOrDefault(s.toDate, today),
        isAppListing: s.isAppListing,
        isInternalListing: s.isInternalListing,
      );
      e.nativerCtrl.text = _trimNum(s.nativerPrice);
      e.marketCtrl.text = _trimNum(s.marketPrice);
      e.locked = !s.isPending && _inValidity(s.fromDate, s.toDate);
      e.markSaved();
      _spuEntries.add(e);
    }
  }

  void _ensureSpuEntry() {
    if (_usesPerPriceListing && _spuEntries.isEmpty) {
      _spuEntries.add(_newSpuEntry());
    }
  }

  void _addSpuEntry() {
    if (_regularPriceCount >= 2) return;
    setState(() => _spuEntries.add(_newSpuEntry()));
  }

  void _removeSpuEntry(int index) {
    if (_spuEntries.length <= 1) return;
    if (_spuEntries[index].isExisting) return; // saved prices can't be deleted
    final removed = _spuEntries[index];
    setState(() => _spuEntries.removeAt(index));
    // dispose after the frame so its text fields are gone from the tree first
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  String? _validateSpuEntries() {
    if (_spuEntries.isEmpty) return 'Add at least one Regular price';
    for (var i = 0; i < _spuEntries.length; i++) {
      final e = _spuEntries[i];
      final n = i + 1;
      final nativer = double.tryParse(e.nativerCtrl.text.trim()) ?? 0;
      final market = double.tryParse(e.marketCtrl.text.trim()) ?? 0;
      if (nativer <= 0 || market <= 0) {
        return 'Price $n: enter the Nativer price and MRP';
      }
      final from = DateTime.tryParse(e.fromDate);
      final to = DateTime.tryParse(e.toDate);
      if (from == null || to == null) {
        return 'Price $n: select valid From / To dates';
      }
      if (to.isBefore(from)) {
        return 'Price $n: Valid To cannot be before Valid From';
      }
    }
    return null;
  }

  String _safeDateOrDefault(String apiDate, String fallback) {
    if (apiDate.isEmpty) return fallback;
    try {
      DateFormat('yyyy-MM-dd').parseStrict(apiDate);
      return apiDate;
    } catch (_) {
      return fallback;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _displayNameCtrl.dispose();
    _tamilNameCtrl.dispose();
    _aliasNameCtrl.dispose();
    _descriptionCtrl.dispose();
    _qtyCtrl.dispose();
    _qsQtyCtrl.dispose();
    _minPriceCtrl.dispose();
    _maxPriceCtrl.dispose();
    _marketPriceCtrl.dispose();
    _pmnPriceCtrl.dispose();
    _nativerPriceCtrl.dispose();
    _offerPriceCtrl.dispose();
    _mrpPriceCtrl.dispose();
    _discountPriceCtrl.dispose();
    _discountPercentageCtrl.dispose();
    for (final e in _spuEntries) {
      e.dispose();
    }
    _anim.dispose();
    _scrollCtrl.dispose();
    _videoCtrl.dispose();
    super.dispose();
  }

  void _goFormStep(int step) {
    if (step == _formStep) return;
    _anim.reset();
    setState(() => _formStep = step);
    _anim.forward();
    _scrollCtrl.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  String _stepSubtitle(String key) {
    switch (key) {
      case 'product':
        return 'Fill in product details';
      case 'pricing':
        return _isEditing
            ? 'Set prices and where they are listed'
            : 'Set the price and listing';
      case 'media':
        return _isEditing
            ? 'Audio, video and banner'
            : 'Add audio and video links';
      case 'banner':
        return 'Manage the banner image';
      default:
        return '';
    }
  }

  IconData _stepIcon(String key) {
    switch (key) {
      case 'product':
        return Icons.inventory_2_outlined;
      case 'pricing':
        return Icons.payments_outlined;
      case 'media':
        return Icons.perm_media_outlined;
      case 'banner':
        return Icons.image_outlined;
      default:
        return Icons.circle_outlined;
    }
  }

  // ─── Unit Conversion ─────────────────────────────────────────────────────────
  void _calculateQsQty() {
    final productQty = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (_unitId == null || _qsProduct == null || productQty <= 0) {
      setState(() => _qsQtyCtrl.text = '');
      return;
    }

    final compatible =
        _unitConversions[_qsProduct!.unitId]?.contains(_unitId!) ?? false;
    if (!compatible) {
      setState(() => _qsQtyCtrl.text = '⚠️ Incompatible units');
      return;
    }

    double qsQty = 0;
    final productUnitId = _unitId!;
    final qsUnitId = _qsProduct!.unitId;

    if (qsUnitId == 'UID_00001') {
      if (productUnitId == 'UID_00001')
        qsQty = productQty;
      else if (productUnitId == 'UID_00005')
        qsQty = productQty / 1000;
    } else if (qsUnitId == 'UID_00002') {
      if (productUnitId == 'UID_00002')
        qsQty = productQty;
      else if (productUnitId == 'UID_00003')
        qsQty = productQty / 1000;
    } else if (qsUnitId == 'UID_00003') {
      if (productUnitId == 'UID_00003')
        qsQty = productQty;
      else if (productUnitId == 'UID_00002')
        qsQty = productQty * 1000;
    } else if (qsUnitId == 'UID_00004') {
      if (productUnitId == 'UID_00004') qsQty = productQty;
    } else if (qsUnitId == 'UID_00005') {
      if (productUnitId == 'UID_00005')
        qsQty = productQty;
      else if (productUnitId == 'UID_00001')
        qsQty = productQty * 1000;
    }

    setState(() => _qsQtyCtrl.text = qsQty > 0 ? qsQty.toStringAsFixed(3) : '');
  }

  void _calculateOfferDiscount() {
    final mrp = double.tryParse(_mrpPrice) ?? 0;
    final offer = double.tryParse(_offerPriceVal) ?? 0;
    if (mrp > 0 && offer > 0 && offer < mrp) {
      final discount = mrp - offer;
      final pct = (discount / mrp) * 100;
      setState(() {
        _discountPrice = discount.toStringAsFixed(2);
        _discountPercentage = pct.toStringAsFixed(2);
      });
    } else {
      setState(() {
        _discountPrice = '';
        _discountPercentage = '';
      });
    }
    _discountPriceCtrl.text = _discountPrice;
    _discountPercentageCtrl.text = _discountPercentage;
  }

  // ─── Diff helpers for edit mode ──────────────────────────────────────────────
  bool _numChanged(String currentText, double original) {
    final current = double.tryParse(currentText.trim()) ?? 0;
    return (current - original).abs() > 0.001;
  }

  bool _productFieldsChanged() {
    final o = _editingOriginal;
    if (o == null) return true;
    if (_nameCtrl.text.trim() != o.name) return true;
    if (_displayNameCtrl.text.trim() != o.displayName) return true;
    if (_tamilNameCtrl.text.trim() != (o.tamilName ?? '')) return true;
    if (_aliasNameCtrl.text.trim() != (o.aliasName ?? '')) return true;
    if (_descriptionCtrl.text.trim() != o.description) return true;
    if (_numChanged(_qtyCtrl.text, o.qty)) return true;
    if ((_unitId ?? '') != o.unitId) return true;
    if ((_areaId ?? '') != o.areaId) return true;
    if (_preorder != o.preorder) return true;
    // With per-price listing the flags travel inside each price instead.
    if (!_usesPerPriceListing) {
      if (_isInternalListing != o.isInternalListing) return true;
      if (_isAppListing != o.isAppListing) return true;
    }
    if (_numChanged(_minPriceCtrl.text, o.minPrice ?? 0)) return true;
    if (_numChanged(_maxPriceCtrl.text, o.maxPrice ?? 0)) return true;
    return false;
  }

  bool _priceFieldsChanged() {
    final o = _editingOriginal;
    if (o == null) return true;
    if (_hasActivePriceToday) return false; // pricing locked - nothing to save

    // Every price in the list is a NEW price (the server inserts them).
    if (_usesPerPriceListing) {
      return _spuEntries.any((e) => !e.isExisting || e.isModified);
    }

    // Prices hidden above are already saved - nothing more to submit.
    if ((_hiddenSpuIds.isNotEmpty || _hiddenOfferIds.isNotEmpty) &&
        _priceUpdateType != 'spu') {
      if (_priceUpdateType == 'No' || _savedDealCount > 0) return false;
    }

    final originalType =
        o.spuPrice != null ? 'spu' : (o.offerPrice != null ? 'offer' : 'No');
    if (_priceUpdateType != originalType) return true;

    if (_priceUpdateType == 'spu') {
      final spu = o.spuPrice!;
      final savedType =
          spu.type.isNotEmpty
              ? spu.type
              : (o.type.isNotEmpty ? o.type : 'Regular');
      if (_isAppListing && _type != savedType) return true;
      if (_numChanged(_marketPriceCtrl.text, spu.marketPrice)) return true;
      if (_numChanged(_pmnPriceCtrl.text, spu.pmnPrice)) return true;
      if (_numChanged(_nativerPriceCtrl.text, spu.nativerPrice)) return true;
      if (_spuFromDate != spu.fromDate) return true;
      if (_spuToDate != spu.toDate) return true;
      return false;
    }

    if (_priceUpdateType == 'offer') {
      final offer = o.offerPrice!;
      if (_numChanged(_mrpPriceCtrl.text, offer.mrpPrice)) return true;
      if (_numChanged(_offerPriceCtrl.text, offer.offerPrice)) return true;
      if (_startDate != offer.fromDate) return true;
      if (_startTime != offer.fromTime) return true;
      if (_endDate != offer.toDate) return true;
      if (_endTime != offer.toTime) return true;
      return false;
    }
    return false;
  }

  /// Edit-modal tabs: 1 = Pricing, 2 = Product, 3 = Media.
  ///  • Pricing only                      → 'price'
  ///  • Pricing + Product and/or Media    → 'both'
  ///  • Product and/or Media (no pricing) → null (plain product update)
  String? _computeUpdateType() {
    final pricingChanged = _priceFieldsChanged(); // tab 1
    final productChanged = _productFieldsChanged() || _hasPickedIcon; // tab 2
    final mediaChanged = _hasMediaToSend; // tab 3
    final otherTabsChanged = productChanged || mediaChanged;
    if (pricingChanged && otherTabsChanged) return 'both';
    if (pricingChanged) return 'price';
    return null;
  }

  // ─── Icon picker ──────────────────────────────────────────────────────────────
  Future<void> _pickIcon(int slot) async {
    if (_isReadOnly) return;
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final err = validatePngUpload(fileName: file.name, bytes: bytes);
    if (err != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
        );
      return;
    }
    setState(() {
      _iconSlots[slot - 1] = bytes;
      _iconNames[slot - 1] = file.name;
    });
  }

  void _clearPickedIcon(int slot) {
    if (_isReadOnly) return;
    setState(() {
      _iconSlots[slot - 1] = null;
      _iconNames[slot - 1] = '';
    });
  }

  // Uploads every chosen icon: PID.png, PID_2.png, PID_3.png, PID_4.png
  Future<bool> _safeUploadIcon(String productId) async {
    if (!_hasPickedIcon) return true;
    bool allOk = true;
    for (int i = 0; i < _iconSlots.length; i++) {
      final bytes = _iconSlots[i];
      if (bytes == null) continue;
      final slot = i + 1;
      try {
        await _api.uploadProductIcon(
          productId, // plain product id only (no _2 / _3)
          bytes,
          _iconNames[i], // original picked file name; backend handles the number
          // slot already has an icon -> send its current name from the list
          productImageName: existingIconName(_imageFiles, productId, slot),
        );
        markProductIconsChanged(); // new URL + clear cached image
        final updated = withUploadedIcon(_imageFiles, productId, slot);
        if (mounted) {
          setState(() => _imageFiles = updated);
        } else {
          _imageFiles = updated;
        }
      } catch (_) {
        allOk = false;
      }
    }
    return allOk;
  }

  // ─── Audio / Video ────────────────────────────────────────────────────────────
  Future<void> _pickAudio() async {
    if (_isReadOnly) return;
    // file_picker v12+/v13 API: pickFile() returns PlatformFile? and bytes
    // are read lazily with readAsBytes() (withData / FilePicker.platform removed).
    final PlatformFile? f = await FilePicker.pickFile(type: FileType.audio);
    if (f == null) return; // user cancelled
    Uint8List bytes;
    try {
      bytes = await f.readAsBytes();
    } catch (_) {
      if (!mounted) return;
      setState(() => _formError = 'Could not read the selected audio file');
      return;
    }
    if (bytes.length > _maxAudioBytes) {
      setState(() => _formError = 'Audio file must be under 15 MB');
      return;
    }
    if (!mounted) return;
    setState(() {
      _formError = null;
      _audioBytes = bytes;
      _audioFileName = f.name.isNotEmpty ? f.name : 'audio.mp3';
      _audioRemoved = false;
    });
  }

  void _removeAudio() {
    if (_isReadOnly) return;
    setState(() {
      if (_audioBytes != null) {
        _audioBytes = null;
        _audioFileName = null;
      } else if (_existingAudioUrls.isNotEmpty) {
        _audioRemoved = true;
      }
    });
  }

  void _addVideoUrl() {
    final url = _videoCtrl.text.trim();
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    final valid =
        uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
    if (!valid) {
      setState(
        () => _videoError = 'Enter a valid link starting with http(s)://',
      );
      return;
    }
    if (_videoUrls.contains(url)) {
      setState(() => _videoError = 'This video link is already added');
      return;
    }
    setState(() {
      _videoUrls.add(url);
      _videoCtrl.clear();
      _videoError = null;
    });
  }

  Future<void> _openVideo(String url) async {
    HapticFeedback.selectionClick();
    final uri = Uri.tryParse(url);
    var ok = false;
    if (uri != null) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Couldn't open this video link"),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _removeVideoUrl(int index) {
    setState(() => _videoUrls.removeAt(index));
  }

  bool get _videosChanged {
    if (_videoUrls.length != _originalVideoUrls.length) return true;
    for (var i = 0; i < _videoUrls.length; i++) {
      if (_videoUrls[i] != _originalVideoUrls[i]) return true;
    }
    return false;
  }

  /// Whether the media tab has anything that needs to be sent to the server.
  bool get _hasMediaToSend {
    if (_isEditing) {
      return _audioBytes != null || _audioRemoved || _videosChanged;
    }
    return _audioBytes != null || _videoUrls.isNotEmpty;
  }

  Future<bool> _safeUploadAudioVideo(String productId) async {
    if (!_hasMediaToSend) return true;
    // Server mode is "append": when editing, send only the NEWLY added links
    // so existing videos are not duplicated.
    final videosToSend =
        _isEditing
            ? _videoUrls.where((u) => !_originalVideoUrls.contains(u)).toList()
            : List<String>.from(_videoUrls);
    if (_audioBytes == null && videosToSend.isEmpty && !_audioRemoved) {
      return true;
    }
    try {
      await _api.uploadProductAudioVideo(
        productId: productId,
        productName: _nameCtrl.text.trim(),
        audioBytes: _audioBytes,
        audioFileName: _audioFileName,
        videoUrls: videosToSend,
        removeAudio: _audioRemoved,
      );
      return true;
    } catch (e) {
      debugPrint('Audio/Video upload failed: $e');
      return false;
    }
  }

  // ─── Submit ──────────────────────────────────────────────────────────────────
  Future<void> _submit() async {
    if (_isReadOnly) return;
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null) {
      setState(() => _formError = 'Please select a category');
      return;
    }
    if (_unitId == null) {
      setState(() => _formError = 'Please select a unit');
      return;
    }
    if (_areaId == null) {
      setState(() => _formError = 'Please select an area');
      return;
    }
    if (_descriptionCtrl.text.trim().isEmpty) {
      setState(() => _formError = 'Please enter a description');
      return;
    }
    if (_qsProduct == null) {
      setState(() => _formError = 'No QS product selected');
      return;
    }

    final qty = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (qty <= 0) {
      setState(() => _formError = 'Please enter a valid quantity');
      return;
    }

    final qsQty = double.tryParse(_qsQtyCtrl.text.trim()) ?? 0;
    if (qsQty <= 0) {
      setState(() => _formError = 'Please calculate QS quantity');
      return;
    }

    // Only ONE price (Regular or Deal) may be listed on the App.
    final appErr = _validateAppListing();
    if (appErr != null) {
      setState(() => _formError = appErr);
      return;
    }

    // Validate pricing based on the selected price type.
    if (_priceUpdateType == 'spu') {
      if (_usesPerPriceListing) {
        final err = _validateSpuEntries();
        if (err != null) {
          setState(() => _formError = err);
          return;
        }
      } else if (_spuFromDate.isEmpty ||
          _spuToDate.isEmpty ||
          _marketPrice.isEmpty ||
          _nativerPrice.isEmpty) {
        setState(() => _formError = 'Please fill all SPU fields');
        return;
      }
    } else if (_priceUpdateType == 'offer') {
      if (_startDate.isEmpty ||
          _startTime.isEmpty ||
          _endDate.isEmpty ||
          _endTime.isEmpty ||
          _mrpPrice.isEmpty ||
          _offerPriceVal.isEmpty) {
        setState(() => _formError = 'Please fill all Offer fields');
        return;
      }
      final mrp = double.tryParse(_mrpPrice) ?? 0;
      final offer = double.tryParse(_offerPriceVal) ?? 0;
      if (offer >= mrp) {
        setState(() => _formError = 'Offer price must be less than MRP');
        return;
      }
      final startDT = _combineDateTime(_startDate, _startTime);
      final endDT = _combineDateTime(_endDate, _endTime);
      if (startDT == null || endDT == null || !endDT.isAfter(startDT)) {
        setState(
          () =>
              _formError =
                  'Offer end date/time must be after the start date/time',
        );
        return;
      }
    }

    setState(() {
      _submitting = true;
      _formError = null;
    });

    try {
      // Build price params (always sent — everyone can edit pricing).
      // Regular prices go inside `prices`, each with its own type.
      // Deal / No Price send no type.
      final priceParams = <String, dynamic>{'source_type': _priceUpdateType};

      final staffId = widget.employee?['employee_id']?.toString() ?? '';
      final staffName = widget.employee?['employee_name']?.toString() ?? '';

      Map<String, dynamic> priceEntry({
        String spuId = '',
        String? type, // sent only when App Listing is ticked
        required double marketPrice,
        required double nativerPrice,
        required String fromDate,
        required String toDate,
        required bool isInternal,
        required bool isApp,
      }) => <String, dynamic>{
        if (spuId.isNotEmpty) 'spu_id': spuId,
        if (isApp && type != null && type.isNotEmpty) 'type': type,
        'market_price': marketPrice,
        'pmn_price': 0,
        'nativer_price': nativerPrice,
        'spu_from_date': fromDate,
        'spu_to_date': toDate,
        if (staffId.isNotEmpty) 'staff_id': staffId,
        if (staffName.isNotEmpty) 'staff_name': staffName,
        'is_internal_listing': isInternal,
        'is_app_listing': isApp,
        'source': kIsWeb ? 'web' : 'app',
      };

      if (_priceUpdateType == 'spu' && _usesPerPriceListing) {
        // Edit mode → saved prices are re-sent only when edited (with their
        // spu_id); new prices are sent without an id.
        priceParams['spu_prices'] =
            _spuEntries
                .where((e) => !e.isExisting || e.isModified)
                .map(
                  (e) => priceEntry(
                    spuId: e.spuId,
                    type: (e.isAppListing && !e.isExisting) ? e.type : null,
                    marketPrice: double.tryParse(e.marketCtrl.text.trim()) ?? 0,
                    nativerPrice:
                        double.tryParse(e.nativerCtrl.text.trim()) ?? 0,
                    fromDate: e.fromDate,
                    toDate: e.toDate,
                    isInternal: e.isInternalListing,
                    isApp: e.isAppListing,
                  ),
                )
                .toList();
      } else if (_priceUpdateType == 'spu') {
        priceParams[_isEditing ? 'spu_prices' : 'prices'] = [
          priceEntry(
            type: _isAppListing ? _type : null,
            marketPrice: double.tryParse(_marketPrice) ?? 0,
            nativerPrice: double.tryParse(_nativerPrice) ?? 0,
            fromDate: _spuFromDate,
            toDate: _spuToDate,
            isInternal: _isInternalListing,
            isApp: _isAppListing,
          ),
        ];
      } else if (_priceUpdateType == 'offer') {
        priceParams['mrp_price'] = double.tryParse(_mrpPrice) ?? 0;
        priceParams['offer_price'] = double.tryParse(_offerPriceVal) ?? 0;
        priceParams['discount_price'] = double.tryParse(_discountPrice) ?? 0;
        priceParams['discount_percentage'] =
            double.tryParse(_discountPercentage) ?? 0;
        priceParams['start_date'] = _startDate;
        priceParams['start_time'] = _startTime;
        priceParams['end_date'] = _endDate;
        priceParams['end_time'] = _endTime;
      }

      final productParams = <String, dynamic>{
        'product_name': _nameCtrl.text.trim(),
        'display_name': _displayNameCtrl.text.trim(),
        'tamil_name': _tamilNameCtrl.text.trim(),
        'alias_name': _aliasNameCtrl.text.trim(),
        'description': _descriptionCtrl.text.trim(),
        'category_id': _categoryId,
        'category_name': _categoryName ?? '',
        'unit_id': _unitId,
        'unit': _unitName ?? '',
        'product_qty': qty,
        'area_id': _areaId,
        'area': _areaName ?? '',
        'qs_product_id': _qsProduct!.id,
        'qs_product_name': _qsProduct!.name,
        'qs_unit': _qsProduct!.unit,
        'qs_qty': qsQty.toStringAsFixed(3),
        'preorder': _preorder, // 0 none, 1 stock dependent, 2 stock independent
        if (_minPriceCtrl.text.trim().isNotEmpty ||
            _maxPriceCtrl.text.trim().isNotEmpty)
          'price_range': {
            'min_price': double.tryParse(_minPriceCtrl.text.trim()) ?? 0,
            'max_price': double.tryParse(_maxPriceCtrl.text.trim()) ?? 0,
          },
        // For Regular prices the flags travel inside each `prices` entry.
        if (!_usesPerPriceListing &&
            !(!_isEditing && _priceUpdateType == 'spu')) ...{
          'is_internal_listing':
              _priceUpdateType == 'No' ? false : _isInternalListing,
          'is_app_listing': _priceUpdateType == 'No' ? false : _isAppListing,
        },
      };

      final Map<String, dynamic> params;
      String? updateType;

      if (_isEditing) {
        updateType = _computeUpdateType();
        if (updateType == 'price') {
          params = {
            'product_id': _editingOriginal!.id,
            'update_type': 'price',
            ...priceParams,
          };
        } else if (updateType == 'both') {
          params = {
            'product_id': _editingOriginal!.id,
            'update_type': 'both',
            ...productParams,
            ...priceParams,
          };
        } else {
          params = {'product_id': _editingOriginal!.id, ...productParams};
        }
      } else {
        params = {...productParams, ...priceParams};
      }

      Map<String, dynamic> data;
      bool? iconUploadOk;
      bool? mediaUploadOk;

      if (_isEditing) {
        final futures = <Future>[
          _api.callApi(requestTag: 'update_product_with_price', vcon: params),
        ];
        int? iconIdx;
        int? mediaIdx;
        if (_hasPickedIcon) {
          iconIdx = futures.length;
          futures.add(_safeUploadIcon(_editingOriginal!.id));
        }
        if (_hasMediaToSend) {
          mediaIdx = futures.length;
          futures.add(_safeUploadAudioVideo(_editingOriginal!.id));
        }
        final results = await Future.wait(futures);
        data = results[0] as Map<String, dynamic>;
        if (iconIdx != null) iconUploadOk = results[iconIdx] as bool;
        if (mediaIdx != null) mediaUploadOk = results[mediaIdx] as bool;
      } else {
        data = await _api.callApi(
          requestTag: 'create_product_with_price',
          vcon: params,
        );

        if (data['content'] != null && data['content']['error'] != true) {
          // Product is created — now use the new product_id to attach files
          final newProductId =
              data['content']?['product']?['product_id']?.toString();
          if (newProductId != null && newProductId.isNotEmpty) {
            if (_hasPickedIcon) {
              iconUploadOk = await _safeUploadIcon(newProductId);
            }
            if (_hasMediaToSend) {
              mediaUploadOk = await _safeUploadAudioVideo(newProductId);
            }
          }
        }
      }

      if (data['content'] != null && data['content']['error'] != true) {
        if (mounted) {
          // Prices are approved separately: the server answers with
          // price_approval_submitted + product.price_details[] (status pending).
          final content = data['content'];
          final bool priceApproval =
              content['price_approval_submitted'] == true;
          final details = content['product']?['price_details'];
          final int priceCount = details is List ? details.length : 0;
          final String base =
              _isEditing
                  ? 'Product updated successfully!'
                  : 'Product created successfully!';
          // update_type 'both' = product details saved now + price sent for
          // approval; 'price' = price only. Say so even if the server does not
          // echo price_approval_submitted.
          final bool priceSent =
              priceApproval || updateType == 'both' || updateType == 'price';
          final String successMsg;
          if (updateType == 'both') {
            successMsg =
                priceCount > 0
                    ? 'Product details updated. $priceCount price(s) sent for approval.'
                    : 'Product details updated. Price sent for approval.';
          } else if (updateType == 'price') {
            successMsg =
                priceCount > 0
                    ? '$priceCount price(s) sent for approval.'
                    : 'Price sent for approval.';
          } else if (priceSent) {
            successMsg =
                priceCount > 0
                    ? '$base $priceCount price(s) sent for approval.'
                    : '$base Price sent for approval.';
          } else {
            successMsg = base;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                (iconUploadOk == false && mediaUploadOk == false)
                    ? '$successMsg (icon and audio/video upload failed — please retry by editing the product)'
                    : iconUploadOk == false
                    ? '$successMsg (icon upload failed — you can retry it from the products list)'
                    : mediaUploadOk == false
                    ? '$successMsg (audio/video upload failed — open the product and retry from the Audio & Video tab)'
                    : successMsg,
              ),
              backgroundColor:
                  (iconUploadOk == false || mediaUploadOk == false)
                      ? _aWarning
                      : _aSuccess,
              behavior: SnackBarBehavior.floating,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
          );
        }
        widget.onSuccess();
      } else {
        setState(() {
          _formError =
              data['content']?['message']?.toString() ??
              (_isEditing
                  ? 'Failed to update product'
                  : 'Failed to create product');
        });
      }
    } catch (e) {
      setState(() => _formError = 'An error occurred: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  DateTime? _combineDateTime(String date, String time) {
    try {
      final d = DateFormat('yyyy-MM-dd').parseStrict(date);
      final parts = time.split(':');
      final h = int.tryParse(parts.isNotEmpty ? parts[0] : '0') ?? 0;
      final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
      final s = int.tryParse(parts.length > 2 ? parts[2] : '0') ?? 0;
      return DateTime(d.year, d.month, d.day, h, m, s);
    } catch (_) {
      return null;
    }
  }

  // ─── Date/Time Pickers ──────────────────────────────────────────────────────
  Future<void> _pickDate(
    String current,
    void Function(String) onChanged,
  ) async {
    if (_isReadOnly) return;
    DateTime initial;
    try {
      initial = DateFormat('yyyy-MM-dd').parseStrict(current);
    } catch (_) {
      initial = DateTime.now();
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _aPrimary),
            ),
            child: child!,
          ),
    );
    if (picked != null) {
      onChanged(DateFormat('yyyy-MM-dd').format(picked));
    }
  }

  Future<void> _pickTime(
    String current,
    void Function(String) onChanged,
  ) async {
    if (_isReadOnly) return;
    final parts = current.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.isNotEmpty ? parts[0] : '0') ?? 0,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _aPrimary),
            ),
            child: child!,
          ),
    );
    if (picked != null) {
      final h = picked.hour.toString().padLeft(2, '0');
      final m = picked.minute.toString().padLeft(2, '0');
      onChanged('$h:$m:00');
    }
  }

  String _displayDate(String stored) {
    if (stored.isEmpty) return '';
    try {
      final d = DateFormat('yyyy-MM-dd').parseStrict(stored);
      return DateFormat('dd-MM-yyyy').format(d);
    } catch (_) {
      return stored;
    }
  }

  // ─── BUILD ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final bool isFullscreen = widget.mode == 'fullscreen';

    if (isFullscreen) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 1,
          shadowColor: _aBorder,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _aInk),
            onPressed: widget.onCancel,
          ),
          title: Text(
            _isEditing ? 'Product Management' : 'Add New Product',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _aInk,
              letterSpacing: -0.4,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: _aBorder),
          ),
        ),
        body: Column(
          children: [
            const SizedBox(height: 2),
            Expanded(child: _buildFormContent()),
          ],
        ),
      );
    }

    // Bottom sheet mode
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDDE1EA),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEditing ? 'Product Management' : 'Add New Product',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: _aInk,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Step ${_formStep + 1} of ${_formSteps.length} · '
                          '${_stepSubtitle(_formStepKeys[_formStep])}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: _aSub,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: widget.onCancel,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF0F5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: _aSub,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _buildFormContent()),
          ],
        ),
      ),
    );
  }

  // ─── Shared Form Content ──────────────────────────────────────────────────
  Widget _buildFormContent() {
    final bool isFullscreen = widget.mode == 'fullscreen';

    return Form(
      key: _formKey,
      child: Column(
        children: [
          // ── Live Preview ──────────────────────────────────────
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: isFullscreen ? 6 : 0,
            ),
            child: _buildPreviewCard(),
          ),
          const SizedBox(height: 8),
          // ── Step tabs ────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFEEF0F6),
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(4),
              child: Row(
                children: List.generate(_formSteps.length, (i) {
                  final active = _formStep == i;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => _goFormStep(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        decoration: BoxDecoration(
                          color: active ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow:
                              active
                                  ? [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.07),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                  : [],
                        ),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _stepIcon(_formStepKeys[i]),
                                size: 14,
                                color: active ? _aPrimary : _aSub,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _formSteps[i],
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight:
                                      active
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                  color: active ? _aInk : _aSub,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // ── Body ──────────────────────────────────────────────
          Expanded(
            child: FadeTransition(
              opacity: _fade,
              child: SlideTransition(
                position: _slide,
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    isFullscreen ? 2 : 0,
                    16,
                    16,
                  ),
                  child: _buildStepBody(_formStepKeys[_formStep]),
                ),
              ),
            ),
          ),
          // ── Error ─────────────────────────────────────────────
          if (_formError != null)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _aDanger.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _aDanger.withOpacity(0.2)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: _aDanger,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _formError!,
                      style: const TextStyle(
                        color: _aDanger,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          // ── Bottom bar ────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: const BoxDecoration(
              color: Color(0xFFF8F9FC),
              border: Border(top: BorderSide(color: Color(0xFFEBEDF4))),
            ),
            child: Row(
              children: [
                if (_formStep > 0)
                  Expanded(
                    child: _OBtn(
                      label: 'Back',
                      icon: Icons.arrow_back_rounded,
                      onTap: () => _goFormStep(_formStep - 1),
                    ),
                  )
                else
                  Expanded(
                    child: _OBtn(
                      label: 'Cancel',
                      icon: Icons.close_rounded,
                      onTap: widget.onCancel,
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child:
                      _formStep < _formSteps.length - 1
                          ? _PBtn(
                            label: 'Continue',
                            icon: Icons.arrow_forward_rounded,
                            isLoading: false,
                            onTap: () => _goFormStep(_formStep + 1),
                          )
                          : (widget.openedFromBanner
                              ? _PBtn(
                                label: 'Close',
                                icon: Icons.check_rounded,
                                isLoading: false,
                                onTap: widget.onCancel,
                              )
                              : _PBtn(
                                label:
                                    _isEditing
                                        ? 'Update Product'
                                        : 'Save Product',
                                icon: Icons.check_rounded,
                                isLoading: _submitting,
                                onTap: _submitting ? null : _submit,
                              )),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepBody(String key) {
    switch (key) {
      case 'product':
        return _buildProductStep();
      case 'pricing':
        return _buildPricingStep();
      case 'media':
        return _buildMediaStep();
      case 'banner':
        return _buildBannerStep();
      default:
        return const SizedBox.shrink();
    }
  }

  // ─── Preview Card ────────────────────────────────────────────────────────────
  Widget _buildPreviewCard() {
    final displayName = _displayNameCtrl.text.trim();
    final productName = _nameCtrl.text.trim();
    final name =
        displayName.isNotEmpty
            ? displayName
            : (productName.isNotEmpty ? productName : 'Your product name');
    final hasName = displayName.isNotEmpty || productName.isNotEmpty;

    final qty = _qtyCtrl.text.trim();
    final unit = _unitName ?? '';
    final hasQty = qty.isNotEmpty && unit.isNotEmpty;

    double? price;
    double? struckPrice;
    Color priceColor = _aSub;
    if (_priceUpdateType == 'spu') {
      price = double.tryParse(_nativerPrice);
      struckPrice = double.tryParse(_marketPrice);
      priceColor = _aPrimary;
    } else if (_priceUpdateType == 'offer') {
      price = double.tryParse(_offerPriceVal);
      struckPrice = double.tryParse(_mrpPrice);
      priceColor = _aSuccess;
    }
    final hasPrice = price != null && price > 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: _aPrimary.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _aPrimary.withOpacity(0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _aPrimary.withOpacity(0.16)),
            ),
            child:
                _firstIconBytes != null
                    ? Image.memory(_firstIconBytes!, fit: BoxFit.cover)
                    : (_isEditing && _editingOriginal != null
                        ? ProductIcon(
                          productId: _editingOriginal!.id,
                          imageFiles: _imageFiles,
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                        )
                        : Icon(
                          Icons.image_outlined,
                          color: _aSub.withOpacity(0.6),
                          size: 20,
                        )),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: hasName ? _aInk : _aSub.withOpacity(0.6),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasQty ? '$qty $unit' : 'Qty · Unit',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: hasQty ? _aSub : _aSub.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                hasPrice ? '₹${price!.toStringAsFixed(2)}' : '₹ —',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: hasPrice ? priceColor : _aSub.withOpacity(0.6),
                  letterSpacing: -0.3,
                  height: 1,
                ),
              ),
              if (struckPrice != null && struckPrice > 0) ...[
                const SizedBox(height: 2),
                Text(
                  '₹${struckPrice.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: _aSub,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ─── Step 0: Product Info ──────────────────────────────────────────────────
  Widget _buildProductStep() {
    if (!_isReadOnly) return _buildProductStepContent();

    // Opened from the Banner Management screen — Product tab is view-only.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BannerInfoBox(
          label: 'View only',
          text: 'Product details can be edited from the Products screen only.',
          color: _aWarning,
          bgColor: _aWarning.withOpacity(0.08),
        ),
        const SizedBox(height: 10),
        AbsorbPointer(
          absorbing: true,
          child: Opacity(opacity: 0.6, child: _buildProductStepContent()),
        ),
      ],
    );
  }

  Widget _buildProductStepContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fCard(
          children: [
            _sField(
              ctrl: _nameCtrl,
              label: 'Product Name',
              required: true,
              icon: Icons.inventory_2_outlined,
              hintText: 'Enter product name',
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
            _fDiv(),
            _sField(
              ctrl: _displayNameCtrl,
              label: 'Display Name',
              required: true,
              icon: Icons.label_outline_rounded,
              hintText: 'Enter display name',
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
          ],
        ),
        const SizedBox(height: 10),

        _fCard(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _sField(
                    ctrl: _qtyCtrl,
                    label: 'Product Qty',
                    required: true,
                    icon: Icons.scale_outlined,
                    emphasize: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    onChanged: (_) => _calculateQsQty(),
                    validator: (v) {
                      final val = double.tryParse(v?.trim() ?? '');
                      if (val == null || val <= 0) return 'Invalid qty';
                      return null;
                    },
                  ),
                ),
                SizedBox(width: 14),
                Expanded(
                  flex: 2,
                  child: _AutoDropdownField(
                    label: 'Product Unit',
                    required: true,
                    icon: Icons.straighten_rounded,
                    items:
                        widget.units
                            .map((u) => MapEntry(u.id, u.name))
                            .toList(),
                    selectedId: _unitId,
                    errorMessage: 'Select',
                    onSelected:
                        (id, name) => setState(() {
                          _unitId = id;
                          _unitName = name;
                          _calculateQsQty();
                        }),
                    onCleared:
                        () => setState(() {
                          _unitId = null;
                          _unitName = null;
                        }),
                  ),
                ),
              ],
            ),
            _fDiv(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _sField(
                    ctrl: _qsQtyCtrl,
                    label: 'QS Qty (auto)',
                    readOnly: true,
                    icon: Icons.calculate_outlined,
                  ),
                ),
                SizedBox(width: 14),
                Expanded(
                  flex: 2,
                  child: _sField(
                    ctrl: TextEditingController(text: _qsProduct?.unit ?? ''),
                    label: 'QS Unit',
                    readOnly: true,
                    icon: Icons.straighten_rounded,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),

        _fCard(
          children: [
            _AutoDropdownField(
              label: 'Area',
              required: true,
              icon: Icons.place_outlined,
              items: widget.areas.map((a) => MapEntry(a.id, a.name)).toList(),
              selectedId: _areaId,
              errorMessage: 'Select an area',
              onSelected:
                  (id, name) => setState(() {
                    _areaId = id;
                    _areaName = name;
                  }),
              onCleared:
                  () => setState(() {
                    _areaId = null;
                    _areaName = null;
                  }),
            ),
            _fDiv(),
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 4),
              child: Row(
                children: [
                  const Text(
                    'Description',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _aInk,
                      letterSpacing: -0.1,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Text(
                    '*',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _aDanger,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
              ),
              child: TextFormField(
                controller: _descriptionCtrl,
                maxLines: 3,
                style: const TextStyle(
                  fontSize: 15,
                  color: _aGray,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  hintText: 'Add a description…',
                  hintStyle: TextStyle(
                    fontSize: 14,
                    color: _aSub.withOpacity(0.6),
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(16),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Description is required';
                  }
                  return null;
                },
              ),
            ),
            _fDiv(),
            _inlineListingType(),
          ],
        ),
        const SizedBox(height: 10),

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _sField(
                ctrl: _tamilNameCtrl,
                label: 'Tamil Name',
                icon: Icons.translate_rounded,
                hintText: 'Tamil name (optional)',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _sField(
                ctrl: _aliasNameCtrl,
                label: 'Alias Name',
                icon: Icons.short_text_rounded,
                hintText: 'Alias name (optional)',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _buildIconPicker(),
      ],
    );
  }

  Widget _buildIconPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 4),
          child: Row(
            children: [
              const Text(
                'Product Icon',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _aInk,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '(optional)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _aSub.withOpacity(0.8),
                ),
              ),
            ],
          ),
        ),
        ProductIconSlotsPicker(
          picked: _iconSlots,
          existingProductId: _isEditing ? _editingOriginal?.id : null,
          existingImages: _imageFiles,
          readOnly: _isReadOnly,
          onPick: _pickIcon,
          onClear: _clearPickedIcon,
        ),
      ],
    );
  }

  // ─── Step 1: Pricing ────────────────────────────────────────────────────────
  String _activePriceLockMessage() {
    final o = _editingOriginal;
    final isDeal = o?.spuPrice == null && o?.offerPrice != null;
    final rawEnd = isDeal ? o?.offerPrice?.toDate : o?.spuPrice?.toDate;
    final end = DateTime.tryParse(rawEnd ?? '');
    final till =
        end != null ? ' till ${DateFormat('dd MMM yyyy').format(end)}' : '';
    return 'An active ${isDeal ? 'Deal' : 'Regular'} price exists for today$till. '
        'Pricing is locked until it ends.';
  }

  // ─── Purchase cost + recommended sales price - compact card (Edit Product) ───
  Widget _buildPurchaseInfoCard() {
    final o = _editingOriginal;
    // A cost of 0 means "no usable purchase bill" (the model maps null -> 0).
    final cost =
        (o?.latestPurchasePrice != null && o!.latestPurchasePrice! > 0)
            ? o.latestPurchasePrice
            : null;
    final recommended = o?.recommendedSalesPrice;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: _aPrimary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _aPrimary.withOpacity(0.18)),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(child: _purchaseStat('Purchase Cost', cost, _aInk)),
            Container(
              width: 1,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: _aPrimary.withOpacity(0.18),
            ),
            Expanded(
              child: _purchaseStat(
                'Recommended Sales Price',
                recommended,
                _aSuccess,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Label on top (always one line), value below: small grey ₹, one space, value.
  Widget _purchaseStat(String label, double? value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _aSub,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            children: [
              if (value != null) ...[
                const TextSpan(
                  text: '₹ ',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _aSub,
                  ),
                ),
                TextSpan(
                  text: value.toStringAsFixed(2),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: valueColor,
                    letterSpacing: -0.2,
                  ),
                ),
              ] else
                const TextSpan(
                  text: '-',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _aSub,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPricingStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.openedFromBanner) ...[
          _BannerInfoBox(
            label: 'View only',
            text: 'Pricing can be edited from the Products screen only.',
            color: _aWarning,
            bgColor: _aWarning.withOpacity(0.08),
          ),
          const SizedBox(height: 10),
        ],

        _priceLockGuard(_buildPricingFields()),

        _buildMinMaxPriceRow(),
        const SizedBox(height: 10),

        if (_isEditing) _buildPurchaseInfoCard(),

        _priceLockGuard(_buildPricingPriceFields()),

        // Single-price forms (Add, Deal, No price, banner view): one pair of
        // listing flags for the product. With a price list, every price has
        // its own flags instead.
        // "No Price" → nothing to list, so the Listed In card is hidden.
        if (!_usesPerPriceListing &&
            _priceUpdateType != 'No' &&
            !_savedDealHidesFields) ...[
          const SizedBox(height: 10),
          _buildListedInCard(),
        ],

        // Saved prices (read-only cards) always come LAST, whichever price
        // type is selected - Regular, Deal or No Price.
        if (_showSavedPrices) ...[
          const SizedBox(height: 14),
          _priceLockGuard(_buildSavedPricesBlock()),
        ],
      ],
    );
  }

  Widget _listedInChecks({
    required bool isApp,
    required bool isInternal,
    required void Function(bool) onApp,
    required void Function(bool) onInternal,
    String? appBlockedReason, // another price already uses the App
  }) {
    // Ticking is blocked; un-ticking is always allowed (to fix a clash).
    final appDisabled = appBlockedReason != null && !isApp;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: _optionCardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _inlineCheck(
                  title: 'App Listing',
                  value: isApp,
                  onChanged: onApp,
                  enabled: !appDisabled,
                ),
              ),
              Expanded(
                child: _inlineCheck(
                  title: 'Internal Listing',
                  value: isInternal,
                  onChanged: onInternal,
                ),
              ),
            ],
          ),
          if (appBlockedReason != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 13,
                    color: isApp ? _aDanger : _aWarning,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      appBlockedReason,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: isApp ? _aDanger : _aWarning,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _liveLockedNote() => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: _aWarning.withOpacity(0.10),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: const [
        Icon(Icons.lock_outline_rounded, size: 14, color: _aWarning),
        SizedBox(width: 6),
        Expanded(
          child: Text(
            'This deal is live now, so it cannot be edited.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _aWarning,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildListedInCard() {
    final card = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cardTitle('Listed In'),
        _listedInChecks(
          isApp: _isAppListing,
          isInternal: _isInternalListing,
          appBlockedReason: _appListingBlockReason(),
          onApp: (v) => setState(() => _isAppListing = v),
          onInternal: (v) => setState(() => _isInternalListing = v),
        ),
        // Type (Regular / Live / Nativer) only for a Regular price on the App.
        if (_isAppListing && _priceUpdateType == 'spu') ...[
          _fDiv(),
          _priceTypeSelector(
            value: _type,
            onChanged: (v) => setState(() => _type = v),
            disabled: _isPriceReadOnly,
          ),
        ],
      ],
    );
    final lockListing =
        _isReadOnly || (_priceUpdateType == 'offer' && _isDealLocked);
    if (!lockListing) return card;
    return AbsorbPointer(
      absorbing: true,
      child: Opacity(opacity: 0.6, child: card),
    );
  }

  // ── Saved prices (Edit Product) ───────────────────────────────────────────
  // Prices that already exist are shown as read-only cards (same look as the
  // price cards on the Product Info screen). Only NEW prices use input fields.
  bool get _showSavedPrices {
    final o = _editingOriginal;
    return _multiPriceMode &&
        o != null &&
        (_savedSpu.isNotEmpty || _savedOffers.isNotEmpty);
  }

  /// A saved Deal already exists (max 1) → no deal fields, just its card.
  bool get _savedDealHidesFields =>
      _multiPriceMode && _priceUpdateType == 'offer' && _savedDealCount >= 1;

  String _fmtPriceWindow(
    String from,
    String to, {
    String? fromTime,
    String? toTime,
  }) {
    String one(String d, String? t) {
      final ds = d.trim();
      if (ds.isEmpty) return '-';
      final hasT = t != null && t.isNotEmpty;
      final parsed = DateTime.tryParse(hasT ? '$ds $t' : ds);
      if (parsed == null) return ds;
      return DateFormat(
        hasT ? 'dd MMM yyyy, hh:mm a' : 'dd MMM yyyy',
      ).format(parsed);
    }

    return '${one(from, fromTime)} → ${one(to, toTime)}';
  }

  Widget _buildSavedPricesBlock() {
    final o = _editingOriginal!;
    // numbering: Regular prices first, then Offers (1, 2, 3 …)
    var n = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cardTitle('Other available prices'),
        for (final s in _savedSpu)
          _savedPriceCard(
            number: ++n,
            isDeal: false,
            spuId: s.spuId,
            productType: s.type.isNotEmpty ? s.type : o.type,
            price: s.nativerPrice,
            mrp: s.marketPrice,
            validity: _fmtPriceWindow(s.fromDate, s.toDate),
            toDate: s.toDate,
            isApp: s.isAppListing,
            isInternal: s.isInternalListing,
            isCurrent: s.isCurrent,
            status: s.status,
            staffName: s.staffName,
            createdAt: s.createdAt,
            approvedByName: s.approvedByName,
            approvedAt: s.approvedAt,
            rejectionReason: s.rejectionReason,
          ),
        for (final d in _savedOffers)
          _savedPriceCard(
            number: ++n,
            isDeal: true,
            offerId: d.offerId,
            productType: o.type,
            price: d.offerPrice,
            mrp: d.mrpPrice,
            validity: _fmtPriceWindow(
              d.fromDate,
              d.toDate,
              fromTime: d.fromTime,
              toTime: d.toTime,
            ),
            toDate: d.toDate,
            isApp: d.isAppListing,
            isInternal: d.isInternalListing,
            isCurrent: d.isCurrent,
            status: d.status,
            staffName: d.staffName,
            createdAt: d.createdAt,
            approvedByName: d.approvedByName,
            approvedAt: d.approvedAt,
            rejectionReason: d.rejectionReason,
          ),
      ],
    );
  }

  /// "2026-11-20 10:30:08" / "28/02/2026 03:08:13 PM" → "20 Nov 26 · 10:30 AM"
  String _fmtPriceStamp(String raw) {
    final s = raw.trim();
    if (s.isEmpty || s == 'null') return '';
    DateTime? d = DateTime.tryParse(s);
    if (d == null) {
      for (final f in const [
        'dd/MM/yyyy hh:mm:ss a',
        'dd/MM/yyyy HH:mm:ss',
        'dd/MM/yyyy hh:mm a',
      ]) {
        try {
          d = DateFormat(f).parse(s);
          break;
        } catch (_) {}
      }
    }
    if (d == null) return s;
    return DateFormat('dd MMM yy · hh:mm a').format(d);
  }

  /// Days-left badge at the end of the validity (grey "Expired" when over).
  Widget _savedDaysLeftBadge(String toDate, {required bool isCurrent}) {
    final end = DateTime.tryParse(toDate.trim());
    if (end == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final endDay = DateTime.utc(end.year, end.month, end.day);
    final days = endDay.difference(today).inDays;

    final String label;
    final Color color;
    final IconData icon;
    if (!isCurrent || days < 0) {
      label = 'Expired';
      color = _aGray;
      icon = Icons.history_rounded;
    } else if (days == 0) {
      label = 'Ends today';
      color = _aDanger;
      icon = Icons.schedule_rounded;
    } else {
      label = days == 1 ? '1 day left' : '$days days left';
      color = days <= 15 ? _aWarning : _aSuccess;
      icon = Icons.schedule_rounded;
    }
    final fg = Color.alphaBlend(Colors.black.withOpacity(0.35), color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _savedPriceCard({
    required int number,
    required bool isDeal,
    String spuId = '',
    String offerId = '',
    required String productType,
    required double price,
    required double mrp,
    required String validity,
    required String toDate,
    required bool isApp,
    required bool isInternal,
    required bool isCurrent,
    required String status,
    required String staffName,
    required String createdAt,
    required String approvedByName,
    required String approvedAt,
    String? rejectionReason,
  }) {
    const footerShade = Color(0xFFF2F5FA);
    final typeColor = isDeal ? _aDanger : _aSuccess;
    final isRejected = status == 'rejected';
    final isPending = status == 'pending';
    final sColor = isRejected ? _aDanger : (isPending ? _aWarning : _aSuccess);
    final sShort = isRejected ? 'Rej' : (isPending ? 'Pend' : 'Appr');
    final sIcon =
        isRejected
            ? Icons.close_rounded
            : (isPending ? Icons.hourglass_top_rounded : Icons.check_rounded);
    final listing = <String>[if (isApp) 'App', if (isInternal) 'Internal'];
    // Only saved Regular prices can be changed (the API works on spu_id).
    final canEdit = !isDeal && spuId.isNotEmpty;
    // Regular and Offer cards both get the App Listing tick (no Type field
    // on saved prices - Type is chosen only for a new Regular price).
    final canListApp = canEdit || (isDeal && offerId.isNotEmpty);
    final canDelete = canEdit || (isDeal && offerId.isNotEmpty);
    final busy = _busySpuIds.contains(isDeal ? offerId : spuId);

    Widget chip(IconData icon, String text, Color bg, Color fg) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );

    // "Appr : name" + date-time below
    Widget stamp({
      required IconData icon,
      required Color iconColor,
      required String label,
      required Color nameColor,
      required String name,
      required String when,
    }) {
      final who = name.trim();
      final at = _fmtPriceStamp(when);
      return Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 14, color: iconColor),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$label : ',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _aSub,
                        ),
                      ),
                      TextSpan(
                        text: who.isEmpty ? '—' : who,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: nameColor,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (at.isNotEmpty)
                  Text(
                    at,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: _aSub,
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFCBD2DF), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1 : number circle + price + MRP
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _aPrimary.withOpacity(0.12),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _aPrimary.withOpacity(0.35),
                            ),
                          ),
                          child: Text(
                            '$number',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: _aPrimary,
                              height: 1.0,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '₹${_trimNum(price)}',
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                color: typeColor,
                                height: 1.05,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text.rich(
                              TextSpan(
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _aGray,
                                ),
                                children: [
                                  const TextSpan(
                                    text: 'MRP',
                                    style: TextStyle(
                                      decoration: TextDecoration.lineThrough,
                                      decorationColor: _aGray,
                                    ),
                                  ),
                                  TextSpan(text: ' ₹${_trimNum(mrp)}'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Row 2 : title + product.type badge + list badge
                    // (starts right under the ₹ symbol: 22 circle + 10 gap)
                    Padding(
                      padding: const EdgeInsets.only(left: 32),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'Nativer price',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _aSub,
                            ),
                          ),
                          if (productType.trim().isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: _aPrimary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                productType.trim(),
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          listing.isEmpty
                              ? chip(
                                Icons.inventory_2_outlined,
                                'List: None',
                                const Color(0xFFF0F3F3),
                                _aSub,
                              )
                              : chip(
                                Icons.inventory_2_outlined,
                                'List: ${listing.join(', ')}',
                                const Color(0xFFFFF0D6),
                                const Color(0xFFB45309),
                              ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Row 3 : validity badge + days-left badge next to it
                    Padding(
                      padding: const EdgeInsets.only(left: 32),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          chip(
                            Icons.calendar_today_outlined,
                            validity,
                            const Color(0xFFF0F3F3),
                            _aInk,
                          ),
                          _savedDaysLeftBadge(toDate, isCurrent: isCurrent),
                        ],
                      ),
                    ),
                    if (canListApp && !isRejected)
                      Padding(
                        padding: const EdgeInsets.only(left: 24, top: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: isApp,
                              visualDensity: VisualDensity.compact,
                              activeColor: _aPrimary,
                              onChanged:
                                  busy
                                      ? null
                                      : (v) =>
                                          isDeal
                                              ? _toggleSavedOfferAppListing(
                                                offerId,
                                                v ?? false,
                                              )
                                              : _toggleSavedAppListing(
                                                spuId,
                                                v ?? false,
                                              ),
                            ),
                            const Text(
                              'App Listing',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: _aInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              // corner ribbon : Regular (spu_prices) / Offer (offer_prices)
              Positioned(
                top: 0,
                right: 0,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (canDelete)
                      Padding(
                        padding: const EdgeInsets.only(top: 3, right: 8),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap:
                              busy
                                  ? null
                                  : () =>
                                      isDeal
                                          ? _hideSavedOffer(offerId)
                                          : _hideSavedPrice(spuId),
                          child: Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _aDanger.withOpacity(0.08),
                            ),
                            child:
                                busy
                                    ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: _aDanger,
                                      ),
                                    )
                                    : const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 17,
                                      color: _aDanger,
                                    ),
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 6, 14, 7),
                      decoration: BoxDecoration(
                        color: typeColor,
                        borderRadius: const BorderRadius.only(
                          bottomLeft: Radius.circular(14),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isDeal
                                ? Icons.local_fire_department_rounded
                                : Icons.sell_outlined,
                            size: 13,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            isDeal ? 'Offer' : 'Regular',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const _PriceDashedLine(),
          // footer : approval | submitted (same light shade, 1 : 1)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    color: footerShade,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    child: stamp(
                      icon: sIcon,
                      iconColor: sColor,
                      label: sShort,
                      nameColor: sColor,
                      name: isPending ? '' : approvedByName,
                      when: isPending ? '' : approvedAt,
                    ),
                  ),
                ),
                Container(width: 1.5, color: Colors.white),
                Expanded(
                  child: Container(
                    color: footerShade,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    child: stamp(
                      icon: Icons.person_rounded,
                      iconColor: _aGray,
                      label: 'Sub',
                      nameColor: _aInk,
                      name: staffName,
                      when: createdAt,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isRejected)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              color: _aDanger.withOpacity(0.07),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 17,
                    color: _aDanger,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Rejection Details',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: _aDanger,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          (rejectionReason ?? '').trim().isEmpty
                              ? 'No reason provided'
                              : rejectionReason!.trim(),
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: _aInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // Edit Product → list of Regular prices, each with its own listing flags.
  Widget _buildMultiSpuPrices() {
    // Max 2 prices - hide the button once two exist.
    final canAdd = _regularPriceCount < 2;
    // With saved prices the button sits ABOVE "Other available prices";
    // with none (fields as usual) it stays under the fields.
    final buttonOnTop = _showSavedPrices;
    final addBtn = Align(
      alignment: Alignment.centerLeft,
      child: _mediaChip(
        icon: Icons.add_rounded,
        label: 'Add another price',
        onTap: _addSpuEntry,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (buttonOnTop && canAdd) ...[addBtn, const SizedBox(height: 10)],
        // Saved prices are shown as cards (see _buildSavedPricesBlock);
        // only NEW prices get input fields.
        for (var i = 0; i < _spuEntries.length; i++)
          if (!_spuEntries[i].isExisting) ...[
            KeyedSubtree(
              key: ObjectKey(_spuEntries[i]),
              child: _buildSpuEntryCard(i),
            ),
            const SizedBox(height: 10),
          ],
        if (!buttonOnTop && canAdd) addBtn,
      ],
    );
  }

  // Compact "Submitted by <staff>" text for the Price-badge row.
  Widget _submittedByInline(String name) {
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text: 'Submitted by ',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: _aSub,
            ),
          ),
          TextSpan(
            text: name,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: _aInk,
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.right,
    );
  }

  // "Submitted by <staff>" line shown on the single Regular / Deal cards.
  Widget _submittedByChip(String name) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          const Icon(Icons.person_outline_rounded, size: 14, color: _aSub),
          const SizedBox(width: 5),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Submitted by ',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: _aSub,
                    ),
                  ),
                  TextSpan(
                    text: name,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _aInk,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpuEntryCard(int i) {
    final e = _spuEntries[i];
    final card = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _aCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _aBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _aPrimary.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Price ${i + 1}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: _aPrimary,
                  ),
                ),
              ),
              // "Submitted by <staff>" at the end of the same row
              if (e.staffName.isNotEmpty)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _submittedByInline(e.staffName),
                    ),
                  ),
                )
              else
                const Spacer(),
              // leave room for the "Live · locked" badge drawn over this row
              if (e.locked) const SizedBox(width: 92),
              if (!e.isExisting && _spuEntries.length > 1)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _removeSpuEntry(i),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: _aDanger,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _sField(
                  ctrl: e.nativerCtrl,
                  label: 'Nativer Price',
                  required: true,
                  icon: Icons.local_offer_outlined,
                  emphasize: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator:
                      (v) =>
                          (double.tryParse(v ?? '') ?? 0) <= 0
                              ? 'Required'
                              : null,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _sField(
                  ctrl: e.marketCtrl,
                  label: 'MRP (Strike out price)',
                  required: true,
                  icon: Icons.trending_up_rounded,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator:
                      (v) =>
                          (double.tryParse(v ?? '') ?? 0) <= 0
                              ? 'Required'
                              : null,
                ),
              ),
            ],
          ),
          _fDiv(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _dateField(
                  e.fromDate,
                  (v) => setState(() {
                    e.fromDate = v;
                    final from = DateTime.tryParse(v);
                    final to = DateTime.tryParse(e.toDate);
                    if (from != null && (to == null || to.isBefore(from))) {
                      e.toDate = DateFormat(
                        'yyyy-MM-dd',
                      ).format(from.add(const Duration(days: 15)));
                    }
                  }),
                  'Valid From',
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _dateField(
                  e.toDate,
                  (v) => setState(() => e.toDate = v),
                  'Valid To',
                ),
              ),
            ],
          ),
          _fDiv(),
          _cardTitle('Listed In'),
          _listedInChecks(
            isApp: e.isAppListing,
            isInternal: e.isInternalListing,
            appBlockedReason: _appListingBlockReason(entry: e),
            onApp: (v) => setState(() => e.isAppListing = v),
            onInternal: (v) => setState(() => e.isInternalListing = v),
          ),
          // Type (Regular / Live / Nativer): only for a NEW Regular price on
          // the App. Saved prices never show / send it.
          if (e.isAppListing && !e.isExisting) ...[
            _fDiv(),
            _priceTypeSelector(
              value: e.type,
              onChanged: (v) => setState(() => e.type = v),
              disabled: e.locked,
            ),
          ],
        ],
      ),
    );
    if (!e.locked) return card;
    // Live price (validity covers today) → read-only.
    return Stack(
      children: [
        Opacity(opacity: 0.6, child: AbsorbPointer(child: card)),
        Positioned(
          top: 10,
          right: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _aWarning.withOpacity(0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.lock_outline_rounded, size: 12, color: _aWarning),
                SizedBox(width: 4),
                Text(
                  'Live · locked',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: _aWarning,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // While an active price exists for today, tapping any pricing control shows a
  // toast instead of editing (the fields underneath are already read-only).
  Widget _priceLockGuard(Widget child) {
    if (!_hasActivePriceToday || widget.openedFromBanner) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _showPriceLockedToast,
      child: AbsorbPointer(child: child),
    );
  }

  void _showPriceLockedToast() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(_activePriceLockMessage()),
          backgroundColor: _aWarning,
          behavior: SnackBarBehavior.floating,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      );
  }

  Widget _buildPricingFields() {
    final priceReadOnly = _isPriceReadOnly;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _radioGroupLabel('Price Type'),
        _radioGroupCard(
          title: 'Price Type',
          options: const [
            MapEntry('spu', 'Regular'),
            MapEntry('offer', 'Deal'),
            MapEntry('No', 'No Price'),
          ],
          groupValue: _priceUpdateType,
          colors: const {'spu': _aPrimary, 'offer': _aSuccess, 'No': _aInk},
          onChanged:
              (v) => setState(() {
                final wasNoPrice = _priceUpdateType == 'No';
                _priceUpdateType = v;
                // No Price → no App / Internal listing.
                if (v == 'No') {
                  _isAppListing = false;
                  _isInternalListing = false;
                } else if (wasNoPrice) {
                  // a price is being added again → Internal ticked by default
                  _isInternalListing = true;
                }
                // Regular already on the App → the new Deal starts un-ticked.
                if (v == 'offer' && _appListingBlockReason() != null) {
                  _isAppListing = false;
                }
                _ensureSpuEntry();
              }),
          disabled: priceReadOnly,
          disabledValues: _disabledPriceTypes,
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  // Type (Regular / Live / Nativer) - belongs to a Regular price only.
  Widget _priceTypeSelector({
    required String value,
    required void Function(String) onChanged,
    bool disabled = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _radioGroupLabel('Type'),
        _radioGroupCard(
          title: 'Type',
          options: const [
            MapEntry('Regular', 'Regular'),
            MapEntry('Live', 'Live'),
            MapEntry('Nativer', 'Nativer'),
          ],
          groupValue: value,
          onChanged: onChanged,
          disabled: disabled,
        ),
      ],
    );
  }

  // Price inputs (Regular / Deal) - shown below the purchase cost card.
  Widget _buildPricingPriceFields() {
    final priceReadOnly = _isPriceReadOnly;
    final dealReadOnly = priceReadOnly || _isDealLocked;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_priceUpdateType == 'spu' && _usesPerPriceListing)
          _buildMultiSpuPrices(),
        // "Other available prices" now sits at the END of the Pricing tab
        // (see _buildPricingStep) so the Regular / Deal fields come first.

        if (_priceUpdateType == 'spu' && !_usesPerPriceListing) ...[
          _fCard(
            children: [
              if ((_editingOriginal?.spuPrice?.staffName ?? '').isNotEmpty) ...[
                _submittedByChip(_editingOriginal!.spuPrice!.staffName),
                const SizedBox(height: 6),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _sField(
                      ctrl: _nativerPriceCtrl,
                      label: 'Nativer Price',
                      required: true,
                      icon: Icons.local_offer_outlined,
                      emphasize: true,
                      readOnly: priceReadOnly,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator:
                          (v) =>
                              (double.tryParse(v ?? '') ?? 0) <= 0
                                  ? 'Required'
                                  : null,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _sField(
                      ctrl: _marketPriceCtrl,
                      label: 'MRP (Strike out price)',
                      required: true,
                      icon: Icons.trending_up_rounded,
                      readOnly: priceReadOnly,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator:
                          (v) =>
                              (double.tryParse(v ?? '') ?? 0) <= 0
                                  ? 'Required'
                                  : null,
                    ),
                  ),
                ],
              ),
              _fDiv(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _dateField(
                      _spuFromDate,
                      (v) => setState(() {
                        _spuFromDate = v;
                        // keep Valid To from falling before Valid From
                        final from = DateTime.tryParse(v);
                        final to = DateTime.tryParse(_spuToDate);
                        if (from != null && (to == null || to.isBefore(from))) {
                          _spuToDate = DateFormat(
                            'yyyy-MM-dd',
                          ).format(from.add(const Duration(days: 15)));
                        }
                      }),
                      'Valid From',
                      readOnly: priceReadOnly,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _spuToDate,
                      (v) => setState(() => _spuToDate = v),
                      'Valid To',
                      readOnly: priceReadOnly,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],

        if (_priceUpdateType == 'offer' && !_savedDealHidesFields) ...[
          if (_isDealLocked) _liveLockedNote(),
          _fCard(
            children: [
              if ((_editingOriginal?.offerPrice?.staffName ?? '')
                  .isNotEmpty) ...[
                _submittedByChip(_editingOriginal!.offerPrice!.staffName),
                const SizedBox(height: 6),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _sField(
                      ctrl: _offerPriceCtrl,
                      label: 'Offer Price',
                      required: true,
                      icon: Icons.local_offer_outlined,
                      emphasize: true,
                      readOnly: dealReadOnly,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (v) {
                        final val = double.tryParse(v ?? '') ?? 0;
                        if (val <= 0) return 'Required';
                        final mrp = double.tryParse(_mrpPrice) ?? 0;
                        if (val >= mrp) return 'Must be < MRP';
                        return null;
                      },
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _sField(
                      ctrl: _mrpPriceCtrl,
                      label: 'MRP (Strike put price)',
                      required: true,
                      icon: Icons.receipt_long_outlined,
                      readOnly: dealReadOnly,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator:
                          (v) =>
                              (double.tryParse(v ?? '') ?? 0) <= 0
                                  ? 'Required'
                                  : null,
                    ),
                  ),
                ],
              ),
              _fDiv(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _sField(
                      ctrl: _discountPriceCtrl,
                      label: 'Discount',
                      readOnly: true,
                      icon: Icons.discount_outlined,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _sField(
                      ctrl: _discountPercentageCtrl,
                      label: 'Discount %',
                      readOnly: true,
                      icon: Icons.percent_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),

          _fCard(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _timeField(
                      _startTime,
                      (v) => setState(() => _startTime = v),
                      'Offer Start Time',
                      required: true,
                      accentColor: _aSuccess,
                      readOnly: dealReadOnly,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _startDate,
                      (v) => setState(() => _startDate = v),
                      'Offer Start Date',
                      accentColor: _aSuccess,
                      readOnly: dealReadOnly,
                    ),
                  ),
                ],
              ),
              _fDiv(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _timeField(
                      _endTime,
                      (v) => setState(() => _endTime = v),
                      'Offer End Time',
                      required: true,
                      accentColor: _aDanger,
                      readOnly: dealReadOnly,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _endDate,
                      (v) => setState(() => _endDate = v),
                      'Offer End Date',
                      accentColor: _aDanger,
                      readOnly: dealReadOnly,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],

        if (_priceUpdateType == 'No')
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _aSub.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Center(
              child: Text(
                'No price will be set. You can update pricing later.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _aSub,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ─── Step: Audio & Video ───────────────────────────────────────────────────
  Widget _mediaCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _aCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _aBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: _aInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: _aSub),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _mediaChip({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    Color color = _aPrimary,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fileSizeLabel(int bytes) {
    final kb = bytes / 1024;
    return kb > 1024
        ? '${(kb / 1024).toStringAsFixed(2)} MB'
        : '${kb.toStringAsFixed(1)} KB';
  }

  String _urlTail(String url) {
    final u = Uri.tryParse(url);
    if (u == null || u.pathSegments.isEmpty) return url;
    final last = u.pathSegments.last;
    return last.isEmpty ? url : last;
  }

  Widget _buildMediaStep() {
    final hasNewAudio = _audioBytes != null;
    final hasSavedAudio = _existingAudioUrls.isNotEmpty && !_audioRemoved;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Audio: saved files are playable, new file is staged ─────
        _mediaCard(
          icon: Icons.audiotrack_rounded,
          color: _aPrimary,
          title: 'Audio',
          subtitle:
              _existingAudioUrls.isEmpty
                  ? 'Max 15 MB per file'
                  : '${_existingAudioUrls.length} saved · tap ▶ to listen · max 15 MB per file',
          children: [
            // Saved audios (playable)
            if (hasSavedAudio)
              for (int i = 0; i < _existingAudioUrls.length; i++)
                ProductAudioTile(
                  url: _existingAudioUrls[i],
                  label: 'Audio ${i + 1} · ${_urlTail(_existingAudioUrls[i])}',
                  color: _aPrimary,
                  background: _aBg,
                  textColor: _aInk,
                ),
            if (_existingAudioUrls.isEmpty && !hasNewAudio)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(vertical: 18),
                decoration: BoxDecoration(
                  color: _aBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _aBorder),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.audio_file_outlined,
                      size: 28,
                      color: _aSub.withOpacity(0.7),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'No audio selected',
                      style: TextStyle(fontSize: 12.5, color: _aSub),
                    ),
                  ],
                ),
              ),
            // Newly picked (not uploaded yet)
            if (hasNewAudio)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                decoration: BoxDecoration(
                  color: _aBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _aBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.music_note_rounded,
                      size: 20,
                      color: _aPrimary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _audioFileName ?? 'audio',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _aInk,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_fileSizeLabel(_audioBytes!.length)} · will upload on save',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _aSub,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _mediaChip(
                  icon: Icons.upload_file_rounded,
                  label: hasNewAudio ? 'Choose another' : 'Add audio',
                  onTap: _pickAudio,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ── Videos (multiple URLs) ──────────────────────────────────
        _mediaCard(
          icon: Icons.smart_display_rounded,
          color: _aDanger,
          title: 'Videos',
          subtitle: 'Add one or more video links (YouTube, Drive, etc.)',
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _videoCtrl,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addVideoUrl(),
                    onChanged: (_) {
                      if (_videoError != null) {
                        setState(() => _videoError = null);
                      }
                    },
                    style: const TextStyle(fontSize: 13.5, color: _aInk),
                    decoration: InputDecoration(
                      hintText: 'https://…',
                      hintStyle: TextStyle(
                        color: _aSub.withOpacity(0.7),
                        fontSize: 13.5,
                      ),
                      errorText: _videoError,
                      isDense: true,
                      filled: true,
                      fillColor: _aBg,
                      prefixIcon: const Icon(
                        Icons.link_rounded,
                        size: 18,
                        color: _aSub,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _aBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _aBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: _aPrimary,
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: SizedBox(
                    height: 44,
                    child: ElevatedButton(
                      onPressed: _addVideoUrl,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _aPrimary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('Add'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_videoUrls.isEmpty)
              const Text(
                'No videos added yet',
                style: TextStyle(fontSize: 12.5, color: _aSub),
              )
            else
              ...List.generate(_videoUrls.length, (i) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  decoration: BoxDecoration(
                    color: _aBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _aBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _aDanger.withOpacity(0.10),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _aDanger,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          onTap: () => _openVideo(_videoUrls[i]),
                          child: Text(
                            _videoUrls[i],
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: _aPrimary,
                              decoration: TextDecoration.underline,
                              decorationColor: _aPrimary,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Open video',
                        onPressed: () => _openVideo(_videoUrls[i]),
                        icon: const Icon(
                          Icons.play_circle_fill_rounded,
                          size: 22,
                          color: _aDanger,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),

        // ── Banner (edit only — combined into this tab) ─────────────
        if (_isEditing) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _aPrimary.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.image_outlined,
                    color: _aPrimary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Banner',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: _aInk,
                  ),
                ),
              ],
            ),
          ),
          _buildBannerStep(),
        ],
      ],
    );
  }

  // ─── Step 3: Banner ────────────────────────────────────────────────────────
  Widget _buildBannerStep() {
    final p = _editingOriginal;
    if (p == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _aSub.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Center(
          child: Text(
            'Save the product first to manage its banner.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: _aSub,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }
    return _BannerManageTab(product: p, onUploaded: () {});
  }

  // ─── Form Helpers ────────────────────────────────────────────────────────────
  Widget _fCard({required List<Widget> children}) => Column(children: children);
  Widget _fDiv() => const SizedBox(height: 8);

  Widget _sField({
    required TextEditingController ctrl,
    required String label,
    bool required = false,
    required IconData icon,
    Widget? suffix,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    bool readOnly = false,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
    bool emphasize = false,
    String? hintText,
  }) {
    final Color typedColor =
        emphasize
            ? Colors.black
            : (readOnly ? _aSub : (required ? _aInk : _aGray));
    final FontWeight typedWeight =
        emphasize
            ? FontWeight.w700
            : (required ? FontWeight.w600 : FontWeight.w500);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 4),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: emphasize ? _aPrimary : _aInk,
                  letterSpacing: -0.1,
                ),
              ),
              if (required) ...[
                const SizedBox(width: 2),
                const Text(
                  '*',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _aDanger,
                  ),
                ),
              ],
              if (!required && !readOnly) ...[
                const SizedBox(width: 4),
                Text(
                  '(optional)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _aSub.withOpacity(0.8),
                  ),
                ),
              ],
            ],
          ),
        ),
        TextFormField(
          controller: ctrl,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          readOnly: readOnly,
          onChanged: onChanged,
          style: TextStyle(
            fontSize: 15,
            color: typedColor,
            fontWeight: typedWeight,
          ),
          validator: validator,
          decoration: InputDecoration(
            hintText: hintText ?? label,
            hintStyle: TextStyle(
              fontSize: 14,
              color: _aSub.withOpacity(0.6),
              fontWeight: FontWeight.w500,
            ),
            suffixIcon:
                suffix != null
                    ? Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: suffix,
                    )
                    : null,
            suffixIconConstraints: const BoxConstraints(
              minWidth: 0,
              minHeight: 0,
            ),
            filled: true,
            fillColor: readOnly ? const Color(0xFFF5F6FA) : Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: emphasize ? _aPrimary : const Color(0xFFE3E7EF),
                width: emphasize ? 1.4 : 1.2,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: emphasize ? _aPrimary : const Color(0xFFE3E7EF),
                width: emphasize ? 1.4 : 1.2,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _aPrimary, width: 1.6),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _aDanger, width: 1.4),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _aDanger, width: 1.6),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            isDense: true,
            errorStyle: const TextStyle(fontSize: 10.5, height: 0.9),
          ),
        ),
      ],
    );
  }

  Widget _radioGroupCard({
    required String title,
    required List<MapEntry<String, String>> options,
    required String groupValue,
    required void Function(String) onChanged,
    Map<String, Color>? colors,
    bool disabled = false,
    Set<String> disabledValues = const {},
  }) {
    return Opacity(
      opacity: disabled ? 0.55 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: disabled ? const Color(0xFFF5F6FA) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
        ),
        child: Row(
          children:
              options
                  .map(
                    (e) => Expanded(
                      child: _radioOption(
                        value: e.key,
                        label: e.value,
                        groupValue: groupValue,
                        activeColor: colors?[e.key] ?? _aPrimary,
                        onChanged: onChanged,
                        disabled: disabled || disabledValues.contains(e.key),
                        dimmed: disabledValues.contains(e.key) && !disabled,
                      ),
                    ),
                  )
                  .toList(),
        ),
      ),
    );
  }

  Widget _radioOption({
    required String value,
    required String label,
    required String groupValue,
    required void Function(String) onChanged,
    Color activeColor = _aPrimary,
    bool disabled = false,
    bool dimmed = false,
  }) {
    final selected = value == groupValue;
    return Opacity(
      opacity: dimmed ? 0.4 : 1,
      child: GestureDetector(
        onTap: disabled ? null : () => onChanged(value),
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.only(right: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 30,
                height: 30,
                child: Radio<String>(
                  value: value,
                  groupValue: groupValue,
                  onChanged:
                      disabled
                          ? null
                          : (String? newValue) {
                            if (newValue != null) {
                              onChanged(newValue);
                            }
                          },
                  activeColor: activeColor,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? activeColor : _aInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _radioGroupLabel(String title) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 4),
    child: Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: _aInk,
            letterSpacing: -0.1,
          ),
        ),
        const SizedBox(width: 2),
        const Text(
          '*',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _aDanger,
          ),
        ),
      ],
    ),
  );

  String _trimNum(double v) =>
      v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  /// Validates min/max price pair. Both optional, but if both are given
  /// min must not exceed max, and if one is given the other is required.
  String? _validatePriceRange(String? _) {
    final minT = _minPriceCtrl.text.trim();
    final maxT = _maxPriceCtrl.text.trim();
    if (minT.isEmpty && maxT.isEmpty) return null;
    final mn = double.tryParse(minT);
    final mx = double.tryParse(maxT);
    if (mn == null || mx == null) return 'Enter both min & max';
    if (mn > mx) return 'Min must be ≤ max';
    return null;
  }

  /// Section label shown OUTSIDE the option cards.
  Widget _cardTitle(String title, {bool optional = false}) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 4),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: _aInk,
              letterSpacing: -0.1,
            ),
          ),
          if (optional) ...[
            const SizedBox(width: 4),
            Text(
              '(optional)',
              style: TextStyle(fontSize: 12, color: _aSub.withOpacity(0.8)),
            ),
          ],
        ],
      ),
    );
  }

  BoxDecoration get _optionCardDecoration => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
  );

  /// Listing type: title outside, a card holding both radio options on one
  /// row. Tap the selected option again to clear it (value 0).
  Widget _inlineListingType() {
    const options = {
      1: 'Stock dependent listing',
      2: 'Stock independent listing',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cardTitle('Listing Type', optional: true),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: _optionCardDecoration,
          child: Row(
            children: [
              for (final e in options.entries)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap:
                        () => setState(
                          () => _preorder = _preorder == e.key ? 0 : e.key,
                        ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Icon(
                            _preorder == e.key
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            size: 20,
                            color: _preorder == e.key ? _aPrimary : _aSub,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              e.value,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: _aInk,
                                fontWeight: FontWeight.w500,
                              ),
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
      ],
    );
  }

  /// Plain checkbox + title (no outer card) — two sit side by side in a row.
  Widget _inlineCheck({
    required String title,
    required bool value,
    required void Function(bool) onChanged,
    bool enabled = true,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: enabled ? () => onChanged(!value) : null,
      child: Row(
        children: [
          Checkbox(
            value: value,
            activeColor: _aPrimary,
            visualDensity: VisualDensity.compact,
            onChanged: enabled ? (v) => onChanged(v ?? false) : null,
          ),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                color: _aInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Min / Max price row — lives on the Pricing tab, under Price Type.
  Widget _buildMinMaxPriceRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _sField(
            ctrl: _minPriceCtrl,
            label: 'Min Price',
            icon: Icons.currency_rupee_rounded,
            hintText: '0.00',
            readOnly: _isReadOnly,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
            ],
            validator: _validatePriceRange,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: _sField(
            ctrl: _maxPriceCtrl,
            label: 'Max Price',
            icon: Icons.currency_rupee_rounded,
            hintText: '0.00',
            readOnly: _isReadOnly,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
            ],
            validator: _validatePriceRange,
          ),
        ),
      ],
    );
  }

  Widget _toggleCard({
    required IconData icon,
    required String title,
    required bool value,
    required void Function(bool) onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: _aSub),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                color: _aInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Switch(value: value, onChanged: onChanged, activeColor: _aPrimary),
        ],
      ),
    );
  }

  Widget _dateField(
    String value,
    void Function(String) onChanged,
    String label, {
    Color accentColor = _aPrimary,
    bool readOnly = false,
  }) {
    return GestureDetector(
      onTap: readOnly ? null : () => _pickDate(value, onChanged),
      child: AbsorbPointer(
        child: _sField(
          ctrl: TextEditingController(text: _displayDate(value)),
          label: label,
          required: true,
          icon: Icons.calendar_today_outlined,
          suffix: Icon(
            Icons.calendar_month_rounded,
            size: 18,
            color: readOnly ? _aSub : accentColor,
          ),
          keyboardType: TextInputType.datetime,
          readOnly: readOnly,
        ),
      ),
    );
  }

  Widget _timeField(
    String value,
    void Function(String) onChanged,
    String label, {
    bool required = false,
    Color accentColor = _aPrimary,
    bool readOnly = false,
  }) {
    return GestureDetector(
      onTap: readOnly ? null : () => _pickTime(value, onChanged),
      child: AbsorbPointer(
        child: _sField(
          ctrl: TextEditingController(text: value),
          label: label,
          required: required,
          icon: Icons.access_time_rounded,
          suffix: Icon(
            Icons.access_time_rounded,
            size: 18,
            color: readOnly ? _aSub : accentColor,
          ),
          keyboardType: TextInputType.datetime,
          readOnly: readOnly,
        ),
      ),
    );
  }
}

// ─── Button helpers ───────────────────────────────────────────────────────────
class _OBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  const _OBtn({required this.label, required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE0E4EF), width: 1.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: _aSub),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _aInk,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isLoading;
  final VoidCallback? onTap;
  const _PBtn({
    required this.label,
    required this.icon,
    required this.isLoading,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 48,
      decoration: BoxDecoration(
        gradient:
            onTap == null
                ? null
                : const LinearGradient(
                  colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
        color: onTap == null ? _aGrayLight : null,
        borderRadius: BorderRadius.circular(14),
        boxShadow:
            onTap == null
                ? []
                : [
                  BoxShadow(
                    color: _aPrimary.withOpacity(0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
      ),
      child:
          isLoading
              ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              )
              : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: onTap == null ? _aSub : Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    icon,
                    size: 16,
                    color: onTap == null ? _aSub : Colors.white,
                  ),
                ],
              ),
    ),
  );
}

// ─── BANNER FILENAME RESOLVER ──────────────────────────────────────────────
// Banner Management screen gets its images from GetBanner.php (the full list)
// and builds the URL from  (path ?? name).split('/').last  →  proxy.
// The Banner tab used to depend ONLY on GetBannerById.php's "filename" field,
// which can come back empty / in a different shape — so the image never
// showed. This resolver uses the SAME source as Banner Management first, and
// only falls back to GetBannerById.php.
Future<String?> _resolveBannerFilename({
  required String type, // 'spu' | 'offer'
  required String id,
}) async {
  final cleanId = id.replaceAll(RegExp(r'^(SPU_|OFR_)'), '').trim();
  if (cleanId.isEmpty) return null;
  final wantPrefix = type == 'spu' ? 'SPU' : 'OFR';

  bool sameId(String a, String b) {
    final ai = int.tryParse(a), bi = int.tryParse(b);
    return (ai != null && bi != null) ? ai == bi : a == b;
  }

  // 1) Same call + same filename logic as Banner Management.
  try {
    final response = await ApiService().getBannersDirect();
    final data = response['content'] as Map<String, dynamic>? ?? response;
    final list = data['banners'] as List? ?? const [];

    String? best;
    int bestPriority = 1 << 30;
    for (final e in list) {
      if (e is! Map) continue;
      final name = e['name']?.toString() ?? '';
      final path = e['path']?.toString();
      final file =
          ((path != null && path.isNotEmpty) ? path : name).split('/').last;
      final m = RegExp(
        r'^(SPU|OFR)_(\d+)',
        caseSensitive: false,
      ).firstMatch(file);
      if (m == null) continue;
      if (m.group(1)!.toUpperCase() != wantPrefix) continue;
      if (!sameId(m.group(2)!, cleanId)) continue;

      final pr =
          int.tryParse(e['priority']?.toString() ?? '') ??
          int.tryParse(
            RegExp(r'_(\d+)\.\w+$').firstMatch(file)?.group(1) ?? '',
          ) ??
          (1 << 29);
      if (best == null || pr < bestPriority) {
        best = file;
        bestPriority = pr;
      }
    }
    print(
      '🖼 resolve[$wantPrefix $cleanId] GetBanner.php → ${list.length} banners, match: $best',
    );
    if (best != null) return best;
  } catch (e) {
    print('🖼 resolve GetBanner.php error: $e');
  }

  // 2) Fallback: GetBannerById.php (strip any folder / URL part).
  try {
    final result = await ApiService().getBannerById(type: type, id: id);
    var fn = (result?['filename'] as String? ?? '').trim();
    if (fn.isEmpty) fn = (result?['url'] as String? ?? '').trim();
    print('🖼 resolve[$wantPrefix $cleanId] GetBannerById → filename: "$fn"');
    if (fn.isNotEmpty) return fn.split('?').first.split('/').last;
  } catch (e) {
    print('🖼 resolve GetBannerById error: $e');
  }

  // 3) Last resort: the PHP lists don't know the file, but it may still be in
  // the banner folder. Ask banner_image_proxy.php directly for the usual names
  // (SPU_<id>.png / .jpg …) and accept the first one that returns a real image.
  final ids = <String>{cleanId};
  final asInt = int.tryParse(cleanId);
  if (asInt != null) {
    ids.add(asInt.toString());
    ids.add(asInt.toString().padLeft(5, '0'));
    ids.add(asInt.toString().padLeft(6, '0'));
  }
  for (final i in ids) {
    for (final ext in const ['png', 'jpg', 'jpeg', 'webp']) {
      final file = '${wantPrefix}_$i.$ext';
      final url = ApiService.bannerImageProxyUrl(file);
      try {
        final r = await http.get(Uri.parse(url));
        final b = r.bodyBytes;
        final isImage =
            r.statusCode == 200 &&
            b.length > 100 &&
            ((b[0] == 0x89 && b[1] == 0x50) || // PNG
                (b[0] == 0xFF && b[1] == 0xD8) || // JPEG
                (b[0] == 0x52 && b[1] == 0x49)); // WEBP (RIFF)
        print(
          '🖼 probe $file → HTTP ${r.statusCode}, ${b.length} bytes, image: $isImage',
        );
        if (isImage) return file;
      } catch (e) {
        print('🖼 probe $file error: $e');
      }
    }
  }
  print('🖼 resolve[$wantPrefix $cleanId] → no banner found anywhere');
  return null;
}

// ─── BANNER MANAGEMENT ─────────────────────────────────────────────────────
class _BannerManageTab extends StatefulWidget {
  final ExistingProduct product;
  final VoidCallback onUploaded;

  const _BannerManageTab({required this.product, required this.onUploaded});

  @override
  State<_BannerManageTab> createState() => _BannerManageTabState();
}

class _BannerManageTabState extends State<_BannerManageTab> {
  late String _bannerType;
  bool _slideForward = true;
  XFile? _pickedFile;
  Uint8List? _pickedBytes;
  String? _pickedName;
  String? _pickedSize;
  String? _pickedDims;
  bool _uploading = false;
  String? _feedbackError;
  String? _feedbackSuccess;
  bool? _hasExistingBanner;
  int _bannerRefreshTick = 0;

  @override
  void initState() {
    super.initState();
    // No manual selection: if an Offer exists it always wins (even when a
    // Regular price exists too); otherwise use whichever one exists.
    _bannerType = _hasOffer ? 'offer' : (_hasSpu ? 'spu' : 'offer');
    _checkExistingBanner();
  }

  bool get _hasSpu =>
      widget.product.spuPrice != null &&
      widget.product.spuPrice!.spuId.isNotEmpty;
  bool get _hasOffer =>
      widget.product.offerPrice != null &&
      widget.product.offerPrice!.offerId.isNotEmpty;

  String get _activeId {
    if (_bannerType == 'spu') return widget.product.spuPrice?.spuId ?? '';
    return widget.product.offerPrice?.offerId ?? '';
  }

  String _fmt(String d) {
    if (d.length < 10) return d;
    return '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
  }

  void _switchBannerType(String newType) {
    if (newType == _bannerType) return;
    setState(() {
      _slideForward = newType == 'offer';
      _bannerType = newType;
      _pickedFile = null;
      _pickedBytes = null;
      _pickedName = null;
      _pickedSize = null;
      _pickedDims = null;
    });
    _checkExistingBanner();
  }

  Future<void> _pickImage() async {
    setState(() {
      _feedbackError = null;
      _feedbackSuccess = null;
    });

    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;

    final bytes = await file.readAsBytes();
    final pngErr = validatePngUpload(fileName: file.name, bytes: bytes);
    if (pngErr != null) {
      if (mounted) setState(() => _feedbackError = pngErr);
      return;
    }
    final kb = bytes.length / 1024;
    final size =
        kb > 1024
            ? '${(kb / 1024).toStringAsFixed(2)} MB'
            : '${kb.toStringAsFixed(1)} KB';

    String dims = '';
    try {
      final codec = await instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      dims = '${frame.image.width} × ${frame.image.height} px';
    } catch (_) {}

    setState(() {
      _pickedFile = file;
      _pickedBytes = bytes;
      _pickedName =
          file.name.length > 26
              ? '${file.name.substring(0, 23)}...'
              : file.name;
      _pickedSize = size;
      _pickedDims = dims;
    });
  }

  void _clearPick() {
    setState(() {
      _pickedFile = null;
      _pickedBytes = null;
      _pickedName = null;
      _pickedSize = null;
      _pickedDims = null;
    });
  }

  Future<void> _checkExistingBanner() async {
    final id = _activeId;
    if (id.isEmpty) {
      if (mounted) setState(() => _hasExistingBanner = false);
      return;
    }
    if (mounted) setState(() => _hasExistingBanner = null);
    try {
      final fn = await _resolveBannerFilename(type: _bannerType, id: id);
      if (mounted) {
        setState(() => _hasExistingBanner = fn != null && fn.isNotEmpty);
      }
    } catch (_) {
      if (mounted) setState(() => _hasExistingBanner = false);
    }
  }

  Future<void> _upload() async {
    if (_pickedFile == null || _pickedBytes == null) {
      setState(() => _feedbackError = 'Please select an image to upload');
      return;
    }
    if (_activeId.isEmpty) {
      setState(
        () =>
            _feedbackError =
                'No active ${_bannerType.toUpperCase()} available for this product',
      );
      return;
    }

    setState(() {
      _uploading = true;
      _feedbackError = null;
      _feedbackSuccess = null;
    });

    try {
      final fileName =
          _pickedFile!.name.isNotEmpty ? _pickedFile!.name : 'banner.jpg';

      await ApiService().uploadProductBanner(
        productId: widget.product.id,
        type: _bannerType,
        id: _activeId,
        imageBytes: _pickedBytes!,
        fileName: fileName,
        businessType: widget.product.businessType,
      );

      setState(() {
        _feedbackSuccess = 'Banner uploaded successfully!';
        _pickedFile = null;
        _pickedBytes = null;
        _pickedName = null;
        _pickedSize = null;
        _pickedDims = null;
        _hasExistingBanner = true;
        _bannerRefreshTick++;
      });
      widget.onUploaded();
    } catch (e) {
      setState(
        () => _feedbackError = e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRect(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final offsetAnim = Tween<Offset>(
                begin: Offset(_slideForward ? 1.0 : -1.0, 0),
                end: Offset.zero,
              ).animate(animation);
              return ClipRect(
                child: SlideTransition(position: offsetAnim, child: child),
              );
            },
            layoutBuilder:
                (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topLeft,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
            child: Column(
              key: ValueKey('$_bannerType-$_bannerRefreshTick-$_pickedName'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ActivePriceInfo(
                  type: _bannerType,
                  spu: widget.product.spuPrice,
                  offer: widget.product.offerPrice,
                  fmt: _fmt,
                ),
                const SizedBox(height: 14),

                if (_pickedBytes != null) ...[
                  const Text(
                    'Choose Banner Image',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _aInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F6FA),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _aBorder),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Padding(
                              padding: EdgeInsets.fromLTRB(10, 8, 0, 0),
                              child: Text(
                                'Preview',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _aSub,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: _uploading ? null : _clearPick,
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _aSub,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                            ),
                          ],
                        ),
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(12),
                          ),
                          child: Image.memory(
                            _pickedBytes!,
                            height: 150,
                            width: double.infinity,
                            fit: BoxFit.contain,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _pickedName ?? '',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _aInk,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                _pickedSize ?? '',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: _aSub,
                                ),
                              ),
                              if (_pickedDims != null &&
                                  _pickedDims!.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  _pickedDims!,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: _aSub,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (_hasExistingBanner == null) ...[
                  const SizedBox(
                    height: 100,
                    child: Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _aPrimary,
                      ),
                    ),
                  ),
                ] else if (_hasExistingBanner == true) ...[
                  const Text(
                    'Current Banner',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _aInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: _BannerPage(
                      key: ValueKey('$_bannerType-$_bannerRefreshTick'),
                      type: _bannerType,
                      rawId: _activeId,
                      businessType: widget.product.businessType,
                    ),
                  ),
                ] else ...[
                  const Text(
                    'Choose Banner Image',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _aInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: _uploading ? null : _pickImage,
                    child: Container(
                      height: 100,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F6FA),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _aBorder,
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 32,
                            color: _aSub,
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Tap to select image',
                            style: TextStyle(
                              fontSize: 12,
                              color: _aSub,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        if (_feedbackError != null)
          _BannerFeedbackBanner(message: _feedbackError!, isError: true),
        if (_feedbackSuccess != null)
          _BannerFeedbackBanner(message: _feedbackSuccess!, isError: false),
        if (_feedbackError != null || _feedbackSuccess != null)
          const SizedBox(height: 10),

        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            onPressed:
                _uploading
                    ? null
                    : (_hasExistingBanner == true && _pickedBytes == null)
                    ? _pickImage
                    : _upload,
            style: ElevatedButton.styleFrom(
              backgroundColor: _aPrimary,
              disabledBackgroundColor: _aPrimary.withOpacity(0.4),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
            icon:
                _uploading
                    ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                    : Icon(
                      (_hasExistingBanner == true && _pickedBytes == null)
                          ? Icons.image_outlined
                          : Icons.upload_rounded,
                      size: 18,
                    ),
            label: Text(
              _uploading
                  ? 'Uploading…'
                  : (_hasExistingBanner == true && _pickedBytes == null)
                  ? 'Change Banner'
                  : 'Upload Banner',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}

class _TypeRadio extends StatelessWidget {
  final String label, value, groupValue;
  final IconData icon;
  final Color iconColor;
  final bool enabled;
  final void Function(String)? onChanged;

  const _TypeRadio({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.groupValue,
    required this.enabled,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value == groupValue;
    final active = enabled && onChanged != null;
    return Expanded(
      child: GestureDetector(
        onTap: active ? () => onChanged!(value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color:
                !enabled
                    ? const Color(0xFFF5F6FA)
                    : selected
                    ? _aPrimary.withOpacity(0.08)
                    : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color:
                  !enabled
                      ? _aBorder
                      : selected
                      ? _aPrimary
                      : _aBorder,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 14, color: !enabled ? _aSub : iconColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: !enabled ? _aSub : _aInk,
                  ),
                ),
              ),
              if (!enabled)
                const Text('N/A', style: TextStyle(fontSize: 10, color: _aSub)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivePriceInfo extends StatelessWidget {
  final String type;
  final SpuPrice? spu;
  final OfferPrice? offer;
  final String Function(String) fmt;

  const _ActivePriceInfo({
    required this.type,
    required this.spu,
    required this.offer,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    final hasSpu = spu != null && spu!.spuId.isNotEmpty;
    final hasOffer = offer != null && offer!.offerId.isNotEmpty;

    if (type == 'spu') {
      if (!hasSpu) {
        return _BannerInfoBox(
          label: 'SPU',
          text: 'No active SPU',
          color: _aSub,
          bgColor: const Color(0xFFF5F6FA),
        );
      }
      return _BannerInfoBox(
        label: 'SPU',
        text:
            '${fmt(spu!.fromDate)} → ${fmt(spu!.toDate)}  ·  ₹${spu!.nativerPrice.toStringAsFixed(2)}  (ID: ${spu!.spuId})',
        color: _aPrimary,
        bgColor: _aPrimary.withOpacity(0.06),
      );
    } else {
      if (!hasOffer) {
        return _BannerInfoBox(
          label: 'Offer',
          text: 'No active Offer',
          color: _aSub,
          bgColor: const Color(0xFFF5F6FA),
        );
      }
      return _BannerInfoBox(
        label: 'Offer',
        text:
            '${fmt(offer!.fromDate)} → ${fmt(offer!.toDate)}  ·  ₹${offer!.offerPrice.toStringAsFixed(2)}  (ID: ${offer!.offerId})',
        color: _aSuccess,
        bgColor: _aSuccess.withOpacity(0.06),
      );
    }
  }
}

class _BannerInfoBox extends StatelessWidget {
  final String label, text;
  final Color color, bgColor;
  const _BannerInfoBox({
    required this.label,
    required this.text,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withOpacity(0.25)),
    ),
    child: RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: '$label  ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          TextSpan(text: text, style: TextStyle(fontSize: 11, color: color)),
        ],
      ),
    ),
  );
}

class _BannerFeedbackBanner extends StatelessWidget {
  final String message;
  final bool isError;
  const _BannerFeedbackBanner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final color = isError ? _aDanger : _aSuccess;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: color, fontSize: 11.5),
      ),
    );
  }
}

class _BannerPage extends StatefulWidget {
  final String type;
  final String rawId;
  final String businessType; // 'hyviun' | 'velon' | ''

  const _BannerPage({
    required this.type,
    required this.rawId,
    this.businessType = '',
    required ValueKey<String> key,
  }) : super(key: key);

  @override
  State<_BannerPage> createState() => _BannerPageState();
}

class _BannerPageState extends State<_BannerPage> {
  bool? _found;
  String? _errorMsg;
  String? _filename;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (widget.rawId.isEmpty) {
      if (mounted) setState(() => _found = false);
      return;
    }
    try {
      final fn =
          (await _resolveBannerFilename(
            type: widget.type,
            id: widget.rawId,
          ))?.trim() ??
          '';
      if (mounted) {
        setState(() {
          _found = fn.isNotEmpty;
          _filename = fn.isNotEmpty ? fn : null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _found = false;
          _errorMsg = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.type == 'spu' ? 'Regular' : 'Offer';

    if (_found == null) {
      return const SizedBox(
        height: 220,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(strokeWidth: 2, color: _aPrimary),
              SizedBox(height: 12),
              Text(
                'Loading banner…',
                style: TextStyle(fontSize: 12, color: _aSub),
              ),
            ],
          ),
        ),
      );
    }

    if (_found == false) {
      return Container(
        height: 220,
        width: double.infinity,
        decoration: BoxDecoration(
          color: _aBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _aBorder),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: 36,
              color: _aSub.withOpacity(0.5),
            ),
            const SizedBox(height: 8),
            Text(
              widget.rawId.isEmpty
                  ? 'No active $label banner for this product'
                  : (_errorMsg ?? 'No $label banner uploaded yet'),
              style: const TextStyle(fontSize: 12, color: _aSub),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: _BannerImage(
        filename: _filename!,
        businessType: widget.businessType,
        height: 220,
        fit: BoxFit.contain,
      ),
    );
  }
}

class _BannerImage extends StatefulWidget {
  final String filename;
  final String businessType;
  final double? width;
  final double? height;
  final BoxFit fit;

  const _BannerImage({
    required this.filename,
    this.businessType = '',
    this.width,
    this.height = 180,
    this.fit = BoxFit.contain,
  });

  @override
  State<_BannerImage> createState() => _BannerImageState();
}

class _BannerImageState extends State<_BannerImage> {
  bool _failed = false;
  bool _triedBytes = false;
  Uint8List? _bytes;
  late String _url;

  @override
  void initState() {
    super.initState();
    _url = _buildUrl();
  }

  /// Same idea as Banner Management's _primeByteCache: if Image.network can't
  /// decode the proxy response directly, fetch it with http.get and show the
  /// raw bytes instead.
  Future<void> _loadBytesFallback() async {
    if (_triedBytes) return;
    _triedBytes = true;
    try {
      final r = await http.get(Uri.parse(_url));
      if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
        if (mounted) setState(() => _bytes = r.bodyBytes);
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _failed = true);
  }

  /// Same as the Banner Management screen: strip any folder path and ALWAYS
  /// load through banner_image_proxy.php (no direct velon folder URL).
  String _buildUrl() =>
      ApiService.bannerImageProxyUrl(widget.filename.split('/').last);

  @override
  void didUpdateWidget(_BannerImage old) {
    super.didUpdateWidget(old);
    if (old.filename != widget.filename ||
        old.businessType != widget.businessType) {
      _failed = false;
      _triedBytes = false;
      _bytes = null;
      _url = _buildUrl();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _placeholder('Failed to load banner');

    if (_bytes != null) {
      return Image.memory(
        _bytes!,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        errorBuilder: (_, __, ___) => _placeholder('Failed to load banner'),
      );
    }

    return Image.network(
      _url,
      key: ValueKey(_url),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _loadBytesFallback();
        });
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: const Center(
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: _aPrimary,
            ),
          ),
        );
      },
      loadingBuilder: (_, child, event) {
        if (event == null) return child;
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: const Center(
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: _aPrimary,
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder(String msg) => Container(
    width: widget.width,
    height: widget.height,
    decoration: BoxDecoration(
      color: _aBg,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _aBorder),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.image_not_supported_outlined, size: 32, color: _aSub),
        const SizedBox(height: 6),
        Text(msg, style: const TextStyle(fontSize: 12, color: _aSub)),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Autocomplete dropdown: tap → shows ALL options, type → filters by "contains".
// ─────────────────────────────────────────────────────────────────────────────
class _AutoDropdownField extends StatefulWidget {
  final String label;
  final bool required;
  final IconData icon;
  final List<MapEntry<String, String>> items; // key = id, value = name
  final String? selectedId;
  final String errorMessage;
  final void Function(String id, String name) onSelected;
  final VoidCallback onCleared;

  const _AutoDropdownField({
    required this.label,
    required this.icon,
    required this.items,
    required this.selectedId,
    required this.onSelected,
    required this.onCleared,
    this.required = false,
    this.errorMessage = 'Select',
  });

  @override
  State<_AutoDropdownField> createState() => _AutoDropdownFieldState();
}

class _AutoDropdownFieldState extends State<_AutoDropdownField> {
  late final TextEditingController _ctrl;
  late final FocusNode _focus;

  String get _selectedName {
    for (final e in widget.items) {
      if (e.key == widget.selectedId) return e.value;
    }
    return '';
  }

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _selectedName);
    _focus = FocusNode()..addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant _AutoDropdownField old) {
    super.didUpdateWidget(old);
    // Keep the text in sync when the value is set from outside
    // (edit mode prefill, items loaded late, etc.).
    if (!_focus.hasFocus &&
        widget.selectedId != null &&
        _ctrl.text != _selectedName) {
      _ctrl.text = _selectedName;
    }
  }

  void _onFocusChange() {
    if (_focus.hasFocus) {
      // Select everything so a new keystroke replaces the old value.
      _ctrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _ctrl.text.length,
      );
      return;
    }
    // Lost focus: accept an exact typed match, otherwise revert.
    final typed = _ctrl.text.trim().toLowerCase();
    MapEntry<String, String>? match;
    for (final e in widget.items) {
      if (e.value.toLowerCase() == typed) {
        match = e;
        break;
      }
    }
    if (match != null) {
      if (match.key != widget.selectedId) {
        widget.onSelected(match.key, match.value);
      }
      _ctrl.text = match.value;
    } else {
      _ctrl.text = _selectedName; // '' when nothing is selected
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  OutlineInputBorder _border(Color c, double w) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c, width: w),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 4),
          child: Row(
            children: [
              Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _aInk,
                  letterSpacing: -0.1,
                ),
              ),
              if (widget.required) ...[
                const SizedBox(width: 2),
                const Text(
                  '*',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _aDanger,
                  ),
                ),
              ],
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final fieldWidth = constraints.maxWidth;
            return RawAutocomplete<MapEntry<String, String>>(
              textEditingController: _ctrl,
              focusNode: _focus,
              displayStringForOption: (o) => o.value,
              optionsBuilder: (TextEditingValue v) {
                final q = v.text.trim().toLowerCase();
                // Empty, or just the already-selected name → show everything.
                if (q.isEmpty || v.text == _selectedName) return widget.items;
                return widget.items.where(
                  (e) => e.value.toLowerCase().contains(q),
                );
              },
              onSelected: (o) => widget.onSelected(o.key, o.value),
              fieldViewBuilder: (context, ctrl, focusNode, onSubmit) {
                return TextFormField(
                  controller: ctrl,
                  focusNode: focusNode,
                  onChanged: (_) {
                    if (widget.selectedId != null) widget.onCleared();
                  },
                  onFieldSubmitted: (_) => onSubmit(),
                  style: const TextStyle(
                    fontSize: 15,
                    color: _aInk,
                    fontWeight: FontWeight.w600,
                  ),
                  validator:
                      (_) =>
                          widget.selectedId == null
                              ? widget.errorMessage
                              : null,
                  decoration: InputDecoration(
                    hintText: 'Select ${widget.label.toLowerCase()}',
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: _aSub.withOpacity(0.6),
                      fontWeight: FontWeight.w500,
                    ),
                    suffixIcon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: _aSub,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    border: _border(const Color(0xFFE3E7EF), 1.2),
                    enabledBorder: _border(const Color(0xFFE3E7EF), 1.2),
                    focusedBorder: _border(_aPrimary, 1.6),
                    errorBorder: _border(_aDanger, 1.4),
                    focusedErrorBorder: _border(_aDanger, 1.6),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                );
              },
              optionsViewBuilder: (context, onSelected, options) {
                final list = options.toList();
                return Align(
                  alignment: Alignment.topLeft,
                  child: Material(
                    elevation: 6,
                    color: _aCard,
                    borderRadius: BorderRadius.circular(12),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: 240,
                        minWidth: fieldWidth,
                        maxWidth: fieldWidth < 220 ? 220 : fieldWidth,
                      ),
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        shrinkWrap: true,
                        itemCount: list.length,
                        separatorBuilder:
                            (_, __) =>
                                const Divider(height: 1, color: _aBorder),
                        itemBuilder: (_, i) {
                          final o = list[i];
                          final selected = o.key == widget.selectedId;
                          return InkWell(
                            onTap: () => onSelected(o),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      o.value,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight:
                                            selected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                        color: selected ? _aPrimary : _aInk,
                                      ),
                                    ),
                                  ),
                                  if (selected)
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      size: 18,
                                      color: _aPrimary,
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
              },
            );
          },
        ),
      ],
    );
  }
}

// ─── One Regular price in the Edit Product price list ────────────────────────
class _SpuPriceEntry {
  final TextEditingController nativerCtrl = TextEditingController();
  final TextEditingController marketCtrl = TextEditingController();
  String type; // Regular | Live | Nativer
  String fromDate;
  String toDate;
  bool isAppListing;
  bool isInternalListing;

  /// Saved price whose validity window covers today → shown read-only.
  bool locked = false;

  /// Set for prices that already exist on the server (populated from the
  /// listing response); empty for prices added in this session.
  final String spuId;
  final String status;

  /// Staff who submitted this price (empty for prices added in this session).
  final String staffName;
  String _savedSig = '';

  _SpuPriceEntry({
    this.type = 'Regular',
    required this.fromDate,
    required this.toDate,
    this.isAppListing = false,
    this.isInternalListing = true,
    this.spuId = '',
    this.status = '',
    this.staffName = '',
  });

  bool get isExisting => spuId.isNotEmpty;

  String get _sig {
    final n = double.tryParse(nativerCtrl.text.trim()) ?? 0;
    final m = double.tryParse(marketCtrl.text.trim()) ?? 0;
    return '$type|$n|$m|$fromDate|$toDate|$isAppListing|$isInternalListing';
  }

  /// Remember the current values as "as saved on the server".
  void markSaved() => _savedSig = _sig;

  bool get isModified => _sig != _savedSig;

  void dispose() {
    nativerCtrl.dispose();
    marketCtrl.dispose();
  }
}

/// Thin dashed separator used inside the saved price cards.
class _PriceDashedLine extends StatelessWidget {
  const _PriceDashedLine();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      child: LayoutBuilder(
        builder: (context, c) {
          final n = (c.maxWidth / 7).floor();
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              n,
              (_) => Container(
                width: 4,
                height: 1,
                color: const Color(0xFFD5DBE6),
              ),
            ),
          );
        },
      ),
    );
  }
}
