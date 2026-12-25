import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import '../Collection/add_collection_screen.dart';
import '../LiveOrders/place_order_screen.dart';

// ─── Design Tokens ─────────────────────────────────────────────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kCard = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB); // Blue-600
const Color _kPrimaryDark = Color(0xFF1D4ED8);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kInfo = Color(0xFF3B82F6);
const Color _kGray = Color(0xFF6B7280);
const Color _kGrayLight = Color(0xFFE5E7EB);

const double _kRadius = 12.0;
const double _kCardRadius = 16.0;
const int _perPage = 25;

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class _Cluster {
  final String id;
  final String name;
  _Cluster({required this.id, required this.name});
  factory _Cluster.fromJson(Map<String, dynamic> j) => _Cluster(
    id: j['id']?.toString() ?? '',
    name: j['name']?.toString() ?? '',
  );

  // The `get_routine_cluster_list` response (used for Purchase clusters)
  // keys its entries as `cluster_id` / `cluster_name` rather than the
  // plain `id` / `name` used by `get_cluster_list`.
  factory _Cluster.fromRoutineJson(Map<String, dynamic> j) => _Cluster(
    id: j['cluster_id']?.toString() ?? '',
    name: j['cluster_name']?.toString() ?? '',
  );
}

class _Employee {
  final String id;
  final String name;
  _Employee({required this.id, required this.name});
  factory _Employee.fromJson(Map<String, dynamic> j) => _Employee(
    id: j['employee_id']?.toString() ?? '',
    name: j['employee_name'] ?? j['name'] ?? '',
  );
}

class _Pagination {
  final int page;
  final int totalPages;
  final int totalCount;
  final bool hasNext;
  final bool hasPrevious;
  _Pagination({
    required this.page,
    required this.totalPages,
    required this.totalCount,
    required this.hasNext,
    required this.hasPrevious,
  });
  factory _Pagination.fromJson(Map<String, dynamic> j) => _Pagination(
    page: int.tryParse(j['page']?.toString() ?? '1') ?? 1,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
    totalCount: int.tryParse(j['total_count']?.toString() ?? '0') ?? 0,
    hasNext: j['has_next'] == true,
    hasPrevious: j['has_previous'] == true,
  );
}

class UserSubscriptionSummary {
  final String productName;
  final String qty;
  final String unitName;
  final String noon;
  final String status;

  UserSubscriptionSummary({
    required this.productName,
    required this.qty,
    required this.unitName,
    required this.noon,
    required this.status,
  });

  factory UserSubscriptionSummary.fromJson(Map<String, dynamic> j) =>
      UserSubscriptionSummary(
        productName: j['product_name']?.toString() ?? '',
        qty: j['qty']?.toString() ?? '',
        unitName: j['unit_name']?.toString() ?? '',
        noon: j['noon']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
      );

  Color get statusColor {
    if (status == 'Start') return _kSuccess;
    if (status == 'Stop') return _kDanger;
    return _kGray;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// USER INFO DETAIL — richer models used only by the "view user" detail sheet
// (subscriptions / packages / customer health, as returned by `user_info`)
// ─────────────────────────────────────────────────────────────────────────────

class UserSubscriptionDetail {
  final String subscriptionId;
  final String productName;
  final String qty;
  final String unitName;
  final String noon;
  final String status;
  final String? subscriptionStatus;
  final String currentStatus;
  final bool isActive;
  final String? fromDate;
  final String? toDate;
  final String? reason;
  final String? notes;
  final String? updatedAt;

  UserSubscriptionDetail({
    required this.subscriptionId,
    required this.productName,
    required this.qty,
    required this.unitName,
    required this.noon,
    required this.status,
    this.subscriptionStatus,
    required this.currentStatus,
    required this.isActive,
    this.fromDate,
    this.toDate,
    this.reason,
    this.notes,
    this.updatedAt,
  });

  factory UserSubscriptionDetail.fromJson(Map<String, dynamic> j) =>
      UserSubscriptionDetail(
        subscriptionId: j['subscription_id']?.toString() ?? '',
        productName: j['product_name']?.toString() ?? '',
        qty: j['qty']?.toString() ?? '',
        unitName: j['unit_name']?.toString() ?? '',
        noon: j['noon']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
        subscriptionStatus: j['subscription_status']?.toString(),
        currentStatus: j['current_status']?.toString() ?? '',
        isActive: j['is_active'] == true,
        fromDate: j['from_date']?.toString(),
        toDate: j['to_date']?.toString(),
        reason: j['reason']?.toString(),
        notes: j['notes']?.toString(),
        updatedAt: j['updated_at']?.toString(),
      );

  Color get statusColor {
    if (isActive) return _kSuccess;
    if (currentStatus.toLowerCase().contains('temp')) return _kWarning;
    return _kDanger;
  }

  String get statusLabel =>
      currentStatus.isEmpty ? '-' : currentStatus.replaceAll('_', ' ');
}

class UserPackageDetail {
  final String packageId;
  final String packageName;
  final String packageDuration;
  final num packagePrice;
  final String categoryName;
  final String startDate;
  final String endDate;
  final int daysElapsed;
  final int daysUntilEnd;
  final String endsInLabel;
  final String status;
  final String addedStaffName;
  final String createdAt;

  UserPackageDetail({
    required this.packageId,
    required this.packageName,
    required this.packageDuration,
    required this.packagePrice,
    required this.categoryName,
    required this.startDate,
    required this.endDate,
    required this.daysElapsed,
    required this.daysUntilEnd,
    required this.endsInLabel,
    required this.status,
    required this.addedStaffName,
    required this.createdAt,
  });

  factory UserPackageDetail.fromJson(Map<String, dynamic> j) =>
      UserPackageDetail(
        packageId: j['package_id']?.toString() ?? '',
        packageName: j['package_name']?.toString() ?? '',
        packageDuration: j['package_duration']?.toString() ?? '',
        packagePrice:
            (j['package_price'] is num)
                ? j['package_price'] as num
                : num.tryParse(j['package_price']?.toString() ?? '0') ?? 0,
        categoryName: j['category_name']?.toString() ?? '',
        startDate: j['start_date']?.toString() ?? '',
        endDate: j['end_date']?.toString() ?? '',
        daysElapsed: int.tryParse(j['days_elapsed']?.toString() ?? '0') ?? 0,
        daysUntilEnd: int.tryParse(j['days_until_end']?.toString() ?? '0') ?? 0,
        endsInLabel: j['ends_in_label']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
        addedStaffName: j['added_staff_name']?.toString() ?? '',
        createdAt: j['created_at']?.toString() ?? '',
      );

  Color get statusColor => status == 'Start' ? _kSuccess : _kDanger;
}

class CustomerHealth {
  final num closingBalance;
  final int activeSubscriptions;
  final int activePackages;
  final num monthlySpendEstimate;
  final String? lastPurchaseDate;
  final String? lastPaymentDate;
  final int daysInactive;
  final bool isActive;
  final bool isPrepaid;

  CustomerHealth({
    required this.closingBalance,
    required this.activeSubscriptions,
    required this.activePackages,
    required this.monthlySpendEstimate,
    this.lastPurchaseDate,
    this.lastPaymentDate,
    required this.daysInactive,
    required this.isActive,
    required this.isPrepaid,
  });

  factory CustomerHealth.fromJson(Map<String, dynamic> j) => CustomerHealth(
    closingBalance:
        (j['closing_balance'] is num)
            ? j['closing_balance'] as num
            : num.tryParse(j['closing_balance']?.toString() ?? '0') ?? 0,
    activeSubscriptions:
        int.tryParse(j['active_subscriptions']?.toString() ?? '0') ?? 0,
    activePackages: int.tryParse(j['active_packages']?.toString() ?? '0') ?? 0,
    monthlySpendEstimate:
        (j['monthly_spend_estimate'] is num)
            ? j['monthly_spend_estimate'] as num
            : num.tryParse(j['monthly_spend_estimate']?.toString() ?? '0') ?? 0,
    lastPurchaseDate: j['last_purchase_date']?.toString(),
    lastPaymentDate: j['last_payment_date']?.toString(),
    daysInactive: int.tryParse(j['days_inactive']?.toString() ?? '0') ?? 0,
    isActive: j['is_active'] == true,
    isPrepaid: j['is_prepaid'] == true,
  );
}

class UserInfoDetail {
  final List<UserSubscriptionDetail> subscriptions;
  final bool hasSubscription;
  final String typeSubscription;
  final int subscriptionBalanceDays;
  final String? subscriptionTier;
  final String dailySubscriptionUsage;
  final List<UserPackageDetail> packages;
  final bool hasPackage;
  final CustomerHealth? customerHealth;

  UserInfoDetail({
    this.subscriptions = const [],
    this.hasSubscription = false,
    this.typeSubscription = '',
    this.subscriptionBalanceDays = 0,
    this.subscriptionTier,
    this.dailySubscriptionUsage = '0.00',
    this.packages = const [],
    this.hasPackage = false,
    this.customerHealth,
  });

  factory UserInfoDetail.fromJson(Map<String, dynamic> content) {
    final subsBlock = content['subscriptions'] as Map<String, dynamic>? ?? {};
    final subsList =
        (subsBlock['subscriptions'] as List? ?? [])
            .map((e) => UserSubscriptionDetail.fromJson(e))
            .toList();

    final pkgBlock = content['packages'] as Map<String, dynamic>? ?? {};
    final pkgList =
        (pkgBlock['packages'] as List? ?? [])
            .map((e) => UserPackageDetail.fromJson(e))
            .toList();

    final healthJson = content['customer_health'] as Map<String, dynamic>?;

    return UserInfoDetail(
      subscriptions: subsList,
      hasSubscription: subsBlock['has_subscription'] == true,
      typeSubscription: subsBlock['type_subscription']?.toString() ?? '',
      subscriptionBalanceDays:
          int.tryParse(
            subsBlock['subscription_balance_days']?.toString() ?? '0',
          ) ??
          0,
      subscriptionTier: subsBlock['subscription_tier']?.toString(),
      dailySubscriptionUsage:
          subsBlock['daily_subscription_usage']?.toString() ?? '0.00',
      packages: pkgList,
      hasPackage: pkgBlock['has_package'] == true,
      customerHealth:
          healthJson != null ? CustomerHealth.fromJson(healthJson) : null,
    );
  }
}

class AppUser {
  final String userId;
  final String firstName;
  final String lastName;
  final String? userTamilname;
  final String mobileNumber;
  final String? alterMobileNumber;
  final String? emailId;
  final String? address;
  final String? area;
  final String? city;
  final String? pincode;
  final String? latLong;
  final String? userProofId;
  final String clusterId;
  final String clusterName;
  final String? purchaseClusterId;
  final String? purchaseClusterName;
  final String? teamName;
  final String? tags;
  final String? paymentMode;
  final String? collectionDays;
  final String? collectionTimeSlotOne;
  final String? collectionTimeSlotTwo;
  final String? timeSlotOneDescription;
  final String? timeSlotTwoDescription;
  final String? addedStaffId;
  final String? addedStaffName;
  final Map<String, bool> roles;
  final List<UserSubscriptionSummary> subscriptions;

  AppUser({
    required this.userId,
    required this.firstName,
    required this.lastName,
    this.userTamilname,
    required this.mobileNumber,
    this.alterMobileNumber,
    this.emailId,
    this.address,
    this.area,
    this.city,
    this.pincode,
    this.latLong,
    this.userProofId,
    required this.clusterId,
    required this.clusterName,
    this.purchaseClusterId,
    this.purchaseClusterName,
    this.teamName,
    this.tags,
    this.paymentMode,
    this.collectionDays,
    this.collectionTimeSlotOne,
    this.collectionTimeSlotTwo,
    this.timeSlotOneDescription,
    this.timeSlotTwoDescription,
    this.addedStaffId,
    this.addedStaffName,
    this.roles = const {},
    this.subscriptions = const [],
  });

  String get fullName => '$firstName $lastName'.trim();

  factory AppUser.fromJson(Map<String, dynamic> j) {
    bool b(dynamic v) {
      if (v == null) return false;
      if (v is bool) return v;
      if (v is num) return v != 0;
      final s = v.toString().trim().toLowerCase();
      if (s.isEmpty || s == '0' || s == 'false' || s == 'no' || s == 'n') {
        return false;
      }
      return true;
    }

    List<UserSubscriptionSummary> parseSubs(dynamic data) {
      if (data == null || data is! List) return [];
      return data.map((e) => UserSubscriptionSummary.fromJson(e)).toList();
    }

    const roleKeys = [
      'customer',
      'admin',
      'business_analyst',
      'collector',
      'maatraan',
      'marketer',
      'operations_analyst',
      'serpaan',
      'superadmin',
      'supplier',
      'thuraan',
    ];
    final flatRoles = j;
    final nestedRoles =
        (j['roles'] is Map)
            ? Map<String, dynamic>.from(j['roles'] as Map)
            : <String, dynamic>{};
    final roles = <String, bool>{};
    for (final key in roleKeys) {
      final val =
          nestedRoles.containsKey(key) ? nestedRoles[key] : flatRoles[key];
      roles[key] = b(val);
    }

    return AppUser(
      userId: j['user_id']?.toString() ?? '',
      firstName: j['first_name']?.toString() ?? '',
      lastName: j['last_name']?.toString() ?? '',
      userTamilname: j['user_tamilname']?.toString(),
      mobileNumber: j['mobile_number']?.toString() ?? '',
      alterMobileNumber: j['alter_mobile_number']?.toString(),
      emailId: j['email_id']?.toString(),
      address: j['address']?.toString(),
      area: j['area']?.toString(),
      city: j['city']?.toString(),
      pincode: j['pincode']?.toString(),
      latLong: j['lat_long']?.toString(),
      userProofId: j['user_proof_id']?.toString(),
      clusterId: j['cluster_id']?.toString() ?? '',
      clusterName: j['cluster_name']?.toString() ?? '',
      purchaseClusterId: j['purchase_cluster_id']?.toString(),
      purchaseClusterName: j['purchase_cluster_name']?.toString(),
      teamName: j['team_name']?.toString(),
      tags: j['tags']?.toString(),
      paymentMode: j['payment_mode']?.toString(),
      collectionDays: j['collection_days']?.toString(),
      collectionTimeSlotOne: j['collection_time_slot_one']?.toString(),
      collectionTimeSlotTwo: j['collection_time_slot_two']?.toString(),
      timeSlotOneDescription: j['time_slot_one_description']?.toString(),
      timeSlotTwoDescription: j['time_slot_two_description']?.toString(),
      addedStaffId: j['added_staff_id']?.toString(),
      addedStaffName: j['added_staff_name']?.toString(),
      roles: roles,
      subscriptions: parseSubs(j['subscriptions']),
    );
  }
}

const List<String> kRoleKeys = [
  'customer',
  'admin',
  'business_analyst',
  'collector',
  'maatraan',
  'marketer',
  'operations_analyst',
  'serpaan',
  'superadmin',
  'supplier',
  'thuraan',
];

const Map<String, String> kRoleLabels = {
  'customer': 'Customer',
  'admin': 'Admin',
  'business_analyst': 'Business analyst',
  'collector': 'Collector',
  'maatraan': 'Maatraan',
  'marketer': 'Marketer',
  'operations_analyst': 'Operations analyst',
  'serpaan': 'Serpaan',
  'superadmin': 'Super admin',
  'supplier': 'Supplier',
  'thuraan': 'Thuraan',
};

// ─────────────────────────────────────────────────────────────────────────────
// USER LIST SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class UserListScreen extends StatefulWidget {
  const UserListScreen({super.key});

  @override
  State<UserListScreen> createState() => _UserListScreenState();
}

class _UserListScreenState extends State<UserListScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Admin';

  @override
  String getAnalyticsPageName() => 'UserListScreen';
  final _api = ApiService();
  final _searchController = TextEditingController();

  String _employeeId = '';
  String _employeeName = '';
  bool _isAdmin = false;

  bool _loading = true;
  bool _refreshing = false;
  String? _loadError;

  List<AppUser> _users = [];
  List<_Cluster> _clusters = [];
  List<_Cluster> _purchaseClusters = [];
  List<_Employee> _employees = [];

  int _currentPage = 1;
  int _totalPages = 1;
  int _totalCount = 0;
  Timer? _searchDebounce;
  List<AppUser> _autocompleteResults = [];
  bool _showAutocomplete = false;

  @override
  void initState() {
    super.initState();
    _loadEmployeeProfile();
    _loadInitialData();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // INITIAL DATA LOADING
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadEmployeeProfile() async {
    try {
      final profile = await _api.getEmployeeProfile();
      if (mounted) {
        setState(() {
          _employeeId = profile['employee_id']?.toString() ?? '';
          _employeeName = profile['name']?.toString() ?? '';
          _isAdmin =
              (profile['is_super_admin'] == true) ||
              (profile['is_admin'] == true) ||
              (profile['is_internal_operations'] == true);
        });
      }
    } catch (e) {
      debugPrint('Error loading employee profile: $e');
    }
  }

  Future<void> _loadInitialData() async {
    await Future.wait([
      _fetchClusters(),
      _fetchPurchaseClusters(),
      _fetchEmployees(),
    ]);
    await _loadUsers();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: FETCH CLUSTERS
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchClusters() async {
    try {
      final data = await _api.callApi(requestTag: 'get_cluster_list', vcon: {});
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['clusters'] as List? ?? [];
        if (mounted) {
          setState(() {
            _clusters = list.map((e) => _Cluster.fromJson(e)).toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching clusters: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: FETCH PURCHASE CLUSTERS (for the Supplier-only "Purchase cluster"
  // field shown on the Basic tab of the add/edit form)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchPurchaseClusters() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_routine_cluster_list',
        vcon: {'department': 'Purchase'},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['clusters'] as List? ?? [];
        if (mounted) {
          setState(() {
            _purchaseClusters =
                list.map((e) => _Cluster.fromRoutineJson(e)).toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching purchase clusters: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: FETCH EMPLOYEES (for "added staff" picker)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchEmployees() async {
    try {
      final data = await _api.callApi(requestTag: 'get_employees', vcon: {});

      // Every response carries the current session's identity under `acon`.
      // Use it as a fallback so "Added by" auto-fills even if the separate
      // profile call hasn't returned yet (or fails).
      final acon = data['acon'] as Map<String, dynamic>?;
      if (acon != null && _employeeId.isEmpty) {
        final sessionId = acon['employee_id']?.toString() ?? '';
        final sessionName = acon['employee_name']?.toString() ?? '';
        if (sessionId.isNotEmpty && mounted) {
          setState(() {
            _employeeId = sessionId;
            _employeeName = sessionName;
          });
        }
      }

      if (data['content'] != null && data['content']['error'] != true) {
        // The employee list comes back under `content.data`, not
        // `content.employees`.
        final list = data['content']['data'] as List? ?? [];
        if (mounted) {
          setState(() {
            _employees = list.map((e) => _Employee.fromJson(e)).toList();
          });
        }
        debugPrint('Fetched ${_employees.length} employees for staff picker');
      } else {
        debugPrint(
          'get_employees returned an error/empty content: ${data['content']}',
        );
      }
    } catch (e) {
      debugPrint('Error fetching employees: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: LOAD USERS (paginated list with subscriptions embedded)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadUsers({bool silent = false}) async {
    if (!mounted) return;
    setState(() {
      if (silent) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _loadError = null;
    });

    try {
      final data = await _api.callApi(
        requestTag: 'user_list_subscription',
        vcon: {'page': _currentPage, 'per_page': _perPage},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['users'] as List? ?? [];
        final users = list.map((e) => AppUser.fromJson(e)).toList();
        final paginationJson = data['content']['pagination'];
        if (mounted) {
          setState(() {
            _users = users;
            if (paginationJson != null) {
              final p = _Pagination.fromJson(paginationJson);
              _currentPage = p.page;
              _totalPages = p.totalPages;
              _totalCount = p.totalCount;
            }
            _loading = false;
            _refreshing = false;
          });
        }
      } else {
        throw Exception(data['content']?['message'] ?? 'Failed to load users');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e.toString();
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: AUTOCOMPLETE (debounced, fires while typing in the search box)
  // ─────────────────────────────────────────────────────────────────────────

  void _onSearchChanged() {
    setState(() {}); // refresh clear-button visibility
    _searchDebounce?.cancel();
    final term = _searchController.text.trim();
    if (term.length < 2) {
      setState(() => _showAutocomplete = false);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      _searchAutocomplete(term);
    });
  }

  Future<void> _searchAutocomplete(String term) async {
    try {
      final data = await _api.callApi(
        requestTag: 'auto_complete_user_list',
        vcon: {'search_term': term},
      );
      if (data['error'] == false && data['data'] is List) {
        final results =
            (data['data'] as List).map((e) => AppUser.fromJson(e)).toList();
        if (mounted) {
          setState(() {
            _autocompleteResults = results;
            _showAutocomplete = results.isNotEmpty;
          });
        }
      } else if (mounted) {
        setState(() => _showAutocomplete = false);
      }
    } catch (e) {
      debugPrint('Error in autocomplete: $e');
      if (mounted) setState(() => _showAutocomplete = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: SEARCH USER LIST (full search, fired on selecting a suggestion
  // or submitting the search box)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _searchUsers(String term) async {
    setState(() {
      _showAutocomplete = false;
      _loading = true;
      _loadError = null;
    });
    try {
      final data = await _api.callApi(
        requestTag: 'search_user_list',
        vcon: {'search_term': term},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['users'] as List? ?? [];
        if (mounted) {
          setState(() {
            _users = list.map((e) => AppUser.fromJson(e)).toList();
            _loading = false;
          });
        }
      } else {
        throw Exception(
          data['content']?['message'] ?? 'No users found matching your search',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e.toString();
          _loading = false;
        });
      }
    }
  }

  void _clearSearch() {
    _searchController.clear();
    _showAutocomplete = false;
    _currentPage = 1;
    _loadUsers();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: CREATE USER
  // ─────────────────────────────────────────────────────────────────────────

  Future<bool> _createUser(Map<String, dynamic> formValues) async {
    final vcon = Map<String, dynamic>.from(formValues);
    vcon['added_staff_id'] = vcon['added_staff_id'] ?? _employeeId;
    vcon['added_staff_name'] = vcon['added_staff_name'] ?? _employeeName;
    for (final role in kRoleKeys) {
      vcon[role] = (vcon[role] == true) ? '1' : '0';
    }

    final data = await _api.callApi(requestTag: 'user_creation', vcon: vcon);

    if (data['content'] != null && data['content']['error'] != true) {
      await _loadUsers();
      return true;
    }
    throw Exception(data['content']?['message'] ?? 'Failed to create user');
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: UPDATE USER
  // ─────────────────────────────────────────────────────────────────────────

  Future<bool> _updateUser(
    String userId,
    Map<String, dynamic> formValues,
  ) async {
    final vcon = Map<String, dynamic>.from(formValues);
    vcon['user_id'] = userId;
    vcon['added_staff_id'] = vcon['added_staff_id'] ?? _employeeId;
    vcon['added_staff_name'] = vcon['added_staff_name'] ?? _employeeName;
    for (final role in kRoleKeys) {
      vcon[role] = (vcon[role] == true) ? '1' : '0';
    }

    final data = await _api.callApi(requestTag: 'update_user', vcon: vcon);

    if (data['content'] != null && data['content']['error'] != true) {
      await _loadUsers();
      return true;
    }
    throw Exception(data['content']?['message'] ?? 'Failed to update user');
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: USER INFO (used by view / edit / manage-subscription entry points)
  // ─────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _fetchUserInfoRaw(String userId) async {
    final data = await _api.callApi(
      requestTag: 'user_info',
      vcon: {'user_id': userId},
    );
    if (data['content'] != null && data['content']['error'] != true) {
      return data['content'] as Map<String, dynamic>;
    }
    throw Exception(data['content']?['message'] ?? 'Failed to load user');
  }

  Future<AppUser> _fetchUserInfo(String userId) async {
    final content = await _fetchUserInfoRaw(userId);
    final userJson = content['user'] as Map<String, dynamic>?;
    if (userJson != null) return AppUser.fromJson(userJson);
    throw Exception('Failed to load user');
  }

  // ─────────────────────────────────────────────────────────────────────────
  // MODAL / NAVIGATION HANDLERS
  // ─────────────────────────────────────────────────────────────────────────

  void _openCreateUserSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _UserFormSheet(
            title: 'Add new user',
            clusters: _clusters,
            purchaseClusters: _purchaseClusters,
            employees: _employees,
            defaultStaffId: _employeeId,
            defaultStaffName: _employeeName,
            onSubmit: _createUser,
          ),
    );
  }

  Future<void> _openEditUserSheet(AppUser user) async {
    AppUser fullUser = user;
    try {
      fullUser = await _fetchUserInfo(user.userId);
    } catch (e) {
      _showSnack('Could not load latest user details: $e', isError: true);
    }
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _UserFormSheet(
            title: 'Edit user',
            existingUser: fullUser,
            clusters: _clusters,
            purchaseClusters: _purchaseClusters,
            employees: _employees,
            defaultStaffId: _employeeId,
            defaultStaffName: _employeeName,
            onSubmit: (values) => _updateUser(fullUser.userId, values),
          ),
    );
  }

  Future<void> _openViewUserSheet(AppUser user) async {
    AppUser fullUser = user;
    UserInfoDetail? detail;
    try {
      final content = await _fetchUserInfoRaw(user.userId);
      final userJson = content['user'] as Map<String, dynamic>?;
      if (userJson != null) fullUser = AppUser.fromJson(userJson);
      detail = UserInfoDetail.fromJson(content);
    } catch (e) {
      // Fall back to the row's existing data if the lookup fails.
      debugPrint('user_info lookup failed, showing cached row data: $e');
    }
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _UserDetailSheet(user: fullUser, detail: detail),
    );
  }

  void _openAddCollectionForUser(AppUser user) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddCollectionScreen(
              isCrmMode: true,
              isFromUser: true,
              fromUserId: user.userId,
              fromUserName: user.fullName,
            ),
      ),
    );
  }

  void _openPlaceOrderForUser(AppUser user) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => PlaceOrderScreen(
              initialUserId: user.userId,
              lockCustomer: true,
            ),
      ),
    );
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _kDanger : _kSuccess,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [_buildSearchBar(), Expanded(child: _buildBody())],
      ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────────

  AppBar _buildAppBar() => AppBar(
    backgroundColor: _kWhite,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _kBorder,
    surfaceTintColor: Colors.transparent,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
      onPressed: () => Navigator.pop(context),
    ),
    title: const Text(
      'User list',
      style: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: _kInk,
        letterSpacing: -0.3,
      ),
    ),
    actions: [
      if (_totalPages > 1) ...[
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_left_rounded,
            size: 30,
            color: _currentPage > 1 ? _kPrimary : _kSubtext,
          ),
          onPressed:
              _currentPage > 1 && !_loading
                  ? () {
                    setState(() => _currentPage--);
                    _loadUsers();
                  }
                  : null,
        ),
        Text(
          '$_currentPage/$_totalPages',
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
            color: _currentPage < _totalPages ? _kPrimary : _kSubtext,
          ),
          onPressed:
              _currentPage < _totalPages && !_loading
                  ? () {
                    setState(() => _currentPage++);
                    _loadUsers();
                  }
                  : null,
        ),
      ],
      const SizedBox(width: 4),
      IconButton(
        icon: Icon(
          Icons.refresh_rounded,
          color: _loading ? _kSubtext : _kPrimary,
        ),
        onPressed:
            _loading
                ? null
                : () {
                  _currentPage = 1;
                  _loadUsers();
                },
        tooltip: 'Refresh',
      ),
      if (_isAdmin)
        IconButton(
          icon: const Icon(Icons.person_add_alt_1_rounded, color: _kPrimary),
          tooltip: 'Add new user',
          onPressed: _openCreateUserSheet,
        ),
      const SizedBox(width: 4),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Search bar with autocomplete dropdown ──────────────────────────────────

  Widget _buildSearchBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: Column(
      children: [
        SizedBox(
          height: 42,
          child: TextField(
            controller: _searchController,
            style: const TextStyle(fontSize: 14, color: _kInk),
            decoration: InputDecoration(
              hintText: 'Search by name, mobile, or user ID...',
              hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 18,
                color: _kSubtext,
              ),
              suffixIcon:
                  _searchController.text.isNotEmpty
                      ? IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: _kSubtext,
                        ),
                        onPressed: _clearSearch,
                      )
                      : null,
              filled: true,
              fillColor: _kBg,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(_kRadius),
                borderSide: const BorderSide(color: _kBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(_kRadius),
                borderSide: const BorderSide(color: _kBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(_kRadius),
                borderSide: const BorderSide(color: _kPrimary, width: 1.5),
              ),
            ),
            onSubmitted: (term) {
              if (term.trim().isNotEmpty) _searchUsers(term.trim());
            },
          ),
        ),
        if (_showAutocomplete) _buildAutocompleteList(),
      ],
    ),
  );

  Widget _buildAutocompleteList() => Container(
    margin: const EdgeInsets.only(top: 6),
    constraints: const BoxConstraints(maxHeight: 260),
    decoration: BoxDecoration(
      color: _kWhite,
      borderRadius: BorderRadius.circular(_kRadius),
      border: Border.all(color: _kBorder),
      boxShadow: [
        BoxShadow(
          color: _kInk.withOpacity(0.08),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: ListView.separated(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      itemCount: _autocompleteResults.length,
      separatorBuilder: (_, __) => const Divider(height: 1, color: _kBorder),
      itemBuilder: (_, i) {
        final u = _autocompleteResults[i];
        return ListTile(
          dense: true,
          title: Text(
            u.fullName.isEmpty ? 'Unknown user' : u.fullName,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${u.userId} · ${u.mobileNumber}',
            style: const TextStyle(fontSize: 11.5, color: _kSubtext),
          ),
          onTap: () {
            _searchController.text = u.userId;
            _searchUsers(u.userId);
          },
        );
      },
    ),
  );

  // ── Body: loading / error / empty / list states ────────────────────────────

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _kDanger.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  color: _kDanger,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kSubtext, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => _loadUsers(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: _kWhite,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_users.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _kBorder,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.search_off_rounded,
                color: _kSubtext,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No users found',
              style: TextStyle(
                color: _kSubtext,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }
    return Stack(
      children: [
        ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          itemCount: _users.length,
          itemBuilder:
              (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _UserCard(
                  user: _users[i],
                  isAdmin: _isAdmin,
                  onTap: () => _openAddCollectionForUser(_users[i]),
                  onView: () => _openViewUserSheet(_users[i]),
                  onEdit: () => _openEditUserSheet(_users[i]),
                  onPlaceOrder: () => _openPlaceOrderForUser(_users[i]),
                ),
              ),
        ),
        if (_refreshing)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: Color(0x1A2563EB),
              valueColor: AlwaysStoppedAnimation<Color>(_kPrimary),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// USER CARD
// ─────────────────────────────────────────────────────────────────────────────

class _UserCard extends StatelessWidget {
  final AppUser user;
  final bool isAdmin;
  final VoidCallback onTap;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onPlaceOrder;

  const _UserCard({
    required this.user,
    required this.isAdmin,
    required this.onTap,
    required this.onView,
    required this.onEdit,
    required this.onPlaceOrder,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(_kCardRadius),
        splashColor: _kPrimary.withOpacity(0.05),
        highlightColor: _kPrimary.withOpacity(0.025),
        child: Container(
          decoration: BoxDecoration(
            color: _kCard,
            borderRadius: BorderRadius.circular(_kCardRadius),
            border: Border.all(color: _kBorder),
            boxShadow: [
              BoxShadow(
                color: _kInk.withOpacity(0.05),
                blurRadius: 20,
                offset: const Offset(0, 8),
                spreadRadius: -10,
              ),
              BoxShadow(
                color: _kInk.withOpacity(0.04),
                blurRadius: 6,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(_kCardRadius),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header: avatar, name, user id, mobile, cluster ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: _kPrimary.withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_rounded,
                          color: _kPrimary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              physics: const ClampingScrollPhysics(),
                              child: Text(
                                user.fullName.isEmpty
                                    ? 'Unnamed user'
                                    : user.fullName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _kInk,
                                  height: 1.2,
                                ),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              user.userId.length > 5
                                  ? user.userId.substring(5)
                                  : user.userId,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: _kSubtext,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                if (user.mobileNumber.isEmpty)
                                  Row(
                                    children: const [
                                      Icon(
                                        Icons.phone_rounded,
                                        size: 13,
                                        color: _kSubtext,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'N/A',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: _kSubtext,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  )
                                else
                                  InkWell(
                                    onTap: () => _callNumber(user.mobileNumber),
                                    borderRadius: BorderRadius.circular(6),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.phone_rounded,
                                          size: 13,
                                          color: _kPrimary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          user.mobileNumber,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: _kPrimary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (user.clusterName.isNotEmpty) ...[
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _kPrimary.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        user.clusterName,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: _kPrimary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Footer: actions ──
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                  decoration: const BoxDecoration(
                    color: _kBg,
                    border: Border(top: BorderSide(color: _kBorder)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Material(
                          color: _kSuccess.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            onTap: onPlaceOrder,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.add_shopping_cart_rounded,
                                    size: 14,
                                    color: _kSuccess,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Place Order',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: _kSuccess,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _IconAction(
                        icon: Icons.visibility_rounded,
                        color: _kInfo,
                        tooltip: 'View details',
                        onTap: onView,
                      ),
                      const SizedBox(width: 8),
                      if (isAdmin)
                        _IconAction(
                          icon: Icons.edit_rounded,
                          color: _kPrimary,
                          tooltip: 'Edit user',
                          onTap: onEdit,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _callNumber(String number) async {
    final uri = Uri(scheme: 'tel', path: number);
    try {
      await launchUrl(uri);
    } catch (_) {
      // Silently ignore if no dialer app is available on the device.
    }
  }
}

class _IconAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _IconAction({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// USER DETAIL SHEET (view-only, mirrors the "View User Modal")
// ─────────────────────────────────────────────────────────────────────────────

class _UserDetailSheet extends StatefulWidget {
  final AppUser user;
  final UserInfoDetail? detail;

  const _UserDetailSheet({required this.user, this.detail});

  @override
  State<_UserDetailSheet> createState() => _UserDetailSheetState();
}

class _UserDetailSheetState extends State<_UserDetailSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  AppUser get user => widget.user;
  UserInfoDetail get detail => widget.detail ?? UserInfoDetail();

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder:
          (_, scrollController) => Container(
            decoration: const BoxDecoration(
              color: _kWhite,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _kBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          user.fullName.isEmpty
                              ? 'User details'
                              : user.fullName,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _kInk,
                          ),
                        ),
                      ),
                      _DetailCloseButton(onTap: () => Navigator.pop(context)),
                    ],
                  ),
                ),
                const Divider(height: 1, color: _kBorder),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: _kBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      indicator: BoxDecoration(
                        color: _kWhite,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x14000000),
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      indicatorSize: TabBarIndicatorSize.tab,
                      labelColor: _kPrimary,
                      unselectedLabelColor: _kSubtext,
                      labelStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      dividerColor: Colors.transparent,
                      padding: const EdgeInsets.all(3),
                      labelPadding: EdgeInsets.zero,
                      tabs: const [
                        Tab(text: 'Basic'),
                        Tab(text: 'Subscriptions'),
                        Tab(text: 'Packages'),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildDetailsTab(scrollController),
                      _buildSubscriptionsTab(),
                      _buildPackagesTab(),
                    ],
                  ),
                ),
              ],
            ),
          ),
    );
  }

  // ── Tab 2: Subscriptions ───────────────────────────────────────────────

  Widget _buildSubscriptionsTab() {
    final subs = detail.subscriptions;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        if (detail.hasSubscription) _subscriptionSummaryCard(),
        if (subs.isEmpty)
          _emptyState(
            icon: Icons.local_drink_outlined,
            message: 'No subscriptions found',
          )
        else
          ...subs.map(_subscriptionCard),
      ],
    );
  }

  Widget _subscriptionSummaryCard() => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _kPrimary.withOpacity(0.06),
      borderRadius: BorderRadius.circular(_kRadius),
      border: Border.all(color: _kPrimary.withOpacity(0.15)),
    ),
    child: Row(
      children: [
        Expanded(
          child: _summaryStat(
            'Plan type',
            detail.typeSubscription.isEmpty
                ? '-'
                : detail.typeSubscription.replaceAll('_', ' '),
          ),
        ),
        Expanded(
          child: _summaryStat(
            'Balance days',
            detail.subscriptionBalanceDays.toString(),
          ),
        ),
        Expanded(
          child: _summaryStat('Daily usage', detail.dailySubscriptionUsage),
        ),
      ],
    ),
  );

  Widget _summaryStat(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 11, color: _kSubtext)),
      const SizedBox(height: 2),
      Text(
        value,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: _kInk,
        ),
      ),
    ],
  );

  Widget _subscriptionCard(UserSubscriptionDetail s) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _kBg,
      borderRadius: BorderRadius.circular(_kRadius),
      border: Border.all(color: _kBorder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                s.productName,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _kInk,
                ),
              ),
            ),
            _statusChip(s.statusLabel, s.statusColor),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${s.qty} ${s.unitName} • ${s.noon}',
          style: const TextStyle(fontSize: 12.5, color: _kSubtext),
        ),
        if (s.reason != null && s.reason!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'Reason: ${s.reason}',
            style: const TextStyle(fontSize: 12, color: _kSubtext),
          ),
        ],
      ],
    ),
  );

  // ── Tab 3: Packages ────────────────────────────────────────────────────

  Widget _buildPackagesTab() {
    final packages = detail.packages;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        if (packages.isEmpty)
          _emptyState(
            icon: Icons.inventory_2_outlined,
            message: 'No packages found',
          )
        else
          ...packages.map(_packageCard),
      ],
    );
  }

  Widget _packageCard(UserPackageDetail p) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _kBg,
      borderRadius: BorderRadius.circular(_kRadius),
      border: Border.all(color: _kBorder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                p.packageName,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _kInk,
                ),
              ),
            ),
            _statusChip(p.status, p.statusColor),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${p.categoryName} • ${p.packageDuration} days • ₹${p.packagePrice}',
          style: const TextStyle(fontSize: 12.5, color: _kSubtext),
        ),
        const SizedBox(height: 6),
        Text(
          '${_fmtDate(p.startDate)} → ${_fmtDate(p.endDate)}',
          style: const TextStyle(fontSize: 12, color: _kSubtext),
        ),
        if (p.endsInLabel.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            p.endsInLabel,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _kPrimary,
            ),
          ),
        ],
      ],
    ),
  );

  // ── Tab 1: Basic (everything else, no delivery info) ───────────────────

  Widget _buildDetailsTab(ScrollController scrollController) {
    final activeRoles =
        kRoleKeys
            .where((r) => user.roles[r] == true)
            .map((r) => kRoleLabels[r] ?? r)
            .toList();
    final userTags =
        (user.tags ?? '')
            .split(',')
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toList();
    final health = detail.customerHealth;

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        _detailSection('Basic information', [
          _detailRow('User ID', user.userId),
          _detailRow(
            'First name',
            user.firstName.isEmpty ? '-' : user.firstName,
          ),
          _detailRow('Last name', user.lastName.isEmpty ? '-' : user.lastName),
          _detailRow('Tamil name', user.userTamilname ?? '-'),
        ]),
        _detailSection('Contact', [
          _detailRow('Mobile', user.mobileNumber),
          _detailRow('Alternate mobile', user.alterMobileNumber ?? '-'),
          _detailRow('Email', user.emailId ?? '-'),
        ]),
        _detailSection('Address', [
          _detailRow('Address', user.address ?? '-'),
          _detailRow('Area', user.area ?? '-'),
          _detailRow('City', user.city ?? '-'),
          _detailRow('Pincode', user.pincode ?? '-'),
        ]),
        _detailSection('System information', [
          _detailRow('Cluster', user.clusterName),
          if ((user.purchaseClusterName ?? '').isNotEmpty)
            _detailRow('Purchase cluster', user.purchaseClusterName!),
          _detailRow('Payment mode', user.paymentMode ?? '-'),
          _detailRow('Added by', user.addedStaffName ?? '-'),
        ]),
        _detailSection('Collection', [
          _detailRow('Collection days', user.collectionDays ?? '-'),
          _detailRow('Slot 1 timing', user.collectionTimeSlotOne ?? '-'),
          _detailRow('Slot 1 description', user.timeSlotOneDescription ?? '-'),
          _detailRow('Slot 2 timing', user.collectionTimeSlotTwo ?? '-'),
          _detailRow('Slot 2 description', user.timeSlotTwoDescription ?? '-'),
        ]),
        if (health != null)
          _detailSection('Customer health', [
            _detailRow('Closing balance', health.closingBalance.toString()),
            _detailRow(
              'Monthly spend (est.)',
              health.monthlySpendEstimate.toString(),
            ),
            _detailRow(
              'Active subscriptions',
              health.activeSubscriptions.toString(),
            ),
            _detailRow('Active packages', health.activePackages.toString()),
            _detailRow('Last purchase', _fmtDate(health.lastPurchaseDate)),
            _detailRow('Last payment', _fmtDate(health.lastPaymentDate)),
            _detailRow('Days inactive', health.daysInactive.toString()),
            _detailRow(
              'Account status',
              health.isActive ? 'Active' : 'Inactive',
            ),
            _detailRow(
              'Billing type',
              health.isPrepaid ? 'Prepaid' : 'Postpaid',
            ),
          ]),
        _detailSection(
          'Roles',
          activeRoles.isEmpty
              ? [
                const Text(
                  'No roles assigned',
                  style: TextStyle(fontSize: 12.5, color: _kSubtext),
                ),
              ]
              : [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children:
                      activeRoles
                          .map(
                            (r) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _kPrimary.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                r,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _kPrimary,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                ),
              ],
        ),
        _detailSection(
          'Tags',
          userTags.isEmpty
              ? [
                const Text(
                  'No tags added',
                  style: TextStyle(fontSize: 12.5, color: _kSubtext),
                ),
              ]
              : [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children:
                      userTags
                          .map(
                            (t) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _kInfo.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '#${t.replaceAll(RegExp(r'\s+'), '')}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _kInfo,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                ),
              ],
        ),
      ],
    );
  }

  // ── Shared helpers ──────────────────────────────────────────────────────

  Widget _emptyState({required IconData icon, required String message}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            Icon(icon, size: 36, color: _kSubtext),
            const SizedBox(height: 10),
            Text(
              message,
              style: const TextStyle(fontSize: 12.5, color: _kSubtext),
            ),
          ],
        ),
      );

  Widget _statusChip(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label.isEmpty ? '-' : label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
    ),
  );

  static const List<String> _kMonthShort = [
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

  /// Formats dates like "26 Feb 2026" (or "26 Feb 2026, 2:54 PM" with time).
  /// Accepts ISO dates ("2026-06-28"), ISO datetimes ("2026-06-30 09:28:54"),
  /// and "dd/MM/yyyy hh:mm:ss AM/PM" strings. Falls back to the raw string
  /// if it can't be parsed.
  String _fmtDate(String? raw, {bool withTime = false}) {
    if (raw == null || raw.trim().isEmpty) return '-';
    final input = raw.trim();
    DateTime? dt;

    final dmy = RegExp(
      r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(AM|PM)?)?$',
      caseSensitive: false,
    ).firstMatch(input);
    if (dmy != null) {
      final day = int.parse(dmy.group(1)!);
      final month = int.parse(dmy.group(2)!);
      final year = int.parse(dmy.group(3)!);
      var hour = int.tryParse(dmy.group(4) ?? '0') ?? 0;
      final minute = int.tryParse(dmy.group(5) ?? '0') ?? 0;
      final second = int.tryParse(dmy.group(6) ?? '0') ?? 0;
      final ampm = dmy.group(7)?.toUpperCase();
      if (ampm == 'PM' && hour != 12) hour += 12;
      if (ampm == 'AM' && hour == 12) hour = 0;
      dt = DateTime(year, month, day, hour, minute, second);
    } else {
      dt = DateTime.tryParse(input);
    }

    if (dt == null) return input;
    final datePart = '${dt.day} ${_kMonthShort[dt.month - 1]} ${dt.year}';
    if (!withTime) return datePart;
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ampmLabel = dt.hour >= 12 ? 'PM' : 'AM';
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$datePart, $hour12:$minute $ampmLabel';
  }

  Widget _detailSection(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: _kSubtext,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: 8),
        ...children,
      ],
    ),
  );

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: _kSubtext),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? '-' : value,
            style: const TextStyle(
              fontSize: 13,
              color: _kInk,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

class _DetailCloseButton extends StatelessWidget {
  final VoidCallback onTap;
  const _DetailCloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.close_rounded, size: 18, color: _kInk),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// USER FORM SHEET (create / edit, mirrors "Create User Modal" / "Edit User Modal")
// ─────────────────────────────────────────────────────────────────────────────

typedef UserFormSubmit = Future<bool> Function(Map<String, dynamic> values);

// ─────────────────────────────────────────────────────────────────────────────
// ADD / EDIT USER — ENHANCED TABBED FORM SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _FormStep {
  final String label;
  _FormStep(this.label);
}

final List<_FormStep> _kFormSteps = [
  _FormStep('Basic'),
  _FormStep('Location'),
  _FormStep('Collection'),
  _FormStep('Hashtags'),
];

// Quick-pick suggestions for the Hashtags tab. Tapping one appends it
// (comma separated) into the tags field.
const List<String> _kTagSuggestions = [
  'Organic Buyer',
  'Premium Buyer',
  'Budget Buyer',
  'Loyal Customer',
  'Repeat Buyer',
  'First Order',
  'Fruit Lover',
  'Vegetable Lover',
  'Seasonal Buyer',
  'Positive Review',
  'Negative Review',
  'Feature Request',
  'Top Spender',
  'High Value Customer',
  'Price Sensitive',
  'New Customer',
  'Active Customer',
  'Inactive Customer',
  'Morning Delivery',
  'Evening Delivery',
  'Delivery Issue',
  'Daily Milk',
  'Alternate Day Milk',
  'Paused Subscription',
  'WhatsApp Member',
  'Push Notification Subscriber',
  'Referral Customer',
  'Needs Follow Up',
  'Complaint Open',
  'Complaint Resolved',
  'Likely To Churn',
  'Upsell Opportunity',
  'Cross Sell Opportunity',
];

const List<String> _kSlotOptions = [
  '8AM-10AM',
  '10AM-12PM',
  '12PM-2PM',
  '2PM-4PM',
  '4PM-6PM',
];

const List<String> _kPaymentModeOptions = ['WEEK', 'MONTH'];
const Map<String, String> _kPaymentModeLabels = {
  'WEEK': 'Weekly',
  'MONTH': 'Monthly',
};

const List<String> _kCollectionDayOptions = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

// ─────────────────────────────────────────────────────────────────────────────
// FORM VALIDATORS (shared by the Add / Edit user form)
// Pure functions: they take a value and return an error message or null.
// They are also run at submit time against the controllers directly, so
// validation still works for tabs that are not currently mounted.
// ─────────────────────────────────────────────────────────────────────────────

class _V {
  _V._();

  static final RegExp _nameChars = RegExp(
    r"^[\p{L}\p{M}\s.'\-]+$",
    unicode: true,
  );
  static final RegExp _placeChars = RegExp(
    r"^[\p{L}\p{M}0-9\s.,'\-/()#]+$",
    unicode: true,
  );
  static final RegExp _tagChars = RegExp(
    r'^[\p{L}\p{M}0-9\s_\-]+$',
    unicode: true,
  );
  static final RegExp _hasLetter = RegExp(r'\p{L}', unicode: true);
  static final RegExp _mobileRx = RegExp(r'^[6-9]\d{9}$');
  static final RegExp _emailRx = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$',
  );
  static final RegExp _pincodeRx = RegExp(r'^[1-9]\d{5}$');
  static final RegExp _proofRx = RegExp(r'^[A-Za-z0-9\-/]+$');

  // ── Input formatters (block bad characters while typing) ──
  static final List<TextInputFormatter> nameFormatters = [
    FilteringTextInputFormatter.allow(
      RegExp(r"[\p{L}\p{M}\s.'\-]", unicode: true),
    ),
  ];
  static final List<TextInputFormatter> digitsFormatters = [
    FilteringTextInputFormatter.digitsOnly,
  ];
  static final List<TextInputFormatter> latLongFormatters = [
    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-\s]')),
  ];
  static final List<TextInputFormatter> proofFormatters = [
    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\-/]')),
  ];

  // ── Shared name-style check ──
  static String? _name(
    String? v,
    String label, {
    required bool required,
    int min = 2,
    int max = 50,
  }) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return required ? '$label is required' : null;
    if (s.length < min) return '$label must be at least $min characters';
    if (s.length > max) return '$label must be under $max characters';
    if (!_nameChars.hasMatch(s) || !_hasLetter.hasMatch(s)) {
      return '$label can only contain letters';
    }
    return null;
  }

  // ── Basic tab ──
  static String? firstName(String? v) =>
      _name(v, 'First name', required: true, min: 2);

  // min 1 so single-letter initials (e.g. "S") are accepted.
  static String? lastName(String? v) =>
      _name(v, 'Last name', required: true, min: 1);

  static String? tamilName(String? v) =>
      _name(v, 'Tamil name', required: false, min: 2, max: 60);

  static String? mobile(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return 'Mobile number is required';
    if (!RegExp(r'^\d+$').hasMatch(s)) return 'Digits only';
    if (s.length != 10) return 'Enter a 10-digit mobile number';
    if (!_mobileRx.hasMatch(s)) return 'Must start with 6, 7, 8 or 9';
    return null;
  }

  static String? altMobile(String? v, {required String primary}) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return null; // optional
    if (!RegExp(r'^\d+$').hasMatch(s)) return 'Digits only';
    if (s.length != 10) return 'Enter a 10-digit mobile number';
    if (!_mobileRx.hasMatch(s)) return 'Must start with 6, 7, 8 or 9';
    if (s == primary.trim()) {
      return 'Alternate number must differ from the mobile number';
    }
    return null;
  }

  static String? email(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return null; // optional
    if (s.length > 100) return 'Email must be under 100 characters';
    if (s.contains('..') || !_emailRx.hasMatch(s)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  static String? cluster(String? v) =>
      (v == null || v.isEmpty) ? 'Select a cluster' : null;

  static String? purchaseCluster(String? v) =>
      (v == null || v.isEmpty) ? 'Select a purchase cluster' : null;

  static String? roles(Map<String, bool> roles) =>
      roles.values.any((e) => e) ? null : 'Select at least one role';

  // If something is typed it must be an actual pick from the list.
  // (Empty is fine: the parent falls back to the logged-in staff.)
  static String? staff(String text, String? selectedId) {
    if (text.trim().isEmpty) return null;
    return (selectedId == null || selectedId.isEmpty)
        ? 'Select a staff member from the list'
        : null;
  }

  static String? proofId(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return null; // optional
    if (s.length < 5) return 'Proof ID must be at least 5 characters';
    if (s.length > 25) return 'Proof ID must be under 25 characters';
    if (!_proofRx.hasMatch(s)) return 'Only letters, numbers, - and / allowed';
    return null;
  }

  // ── Location tab ──
  static String? address(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return null; // optional
    if (s.length < 5) return 'Address is too short (min 5 characters)';
    if (s.length > 200) return 'Address must be under 200 characters';
    return null;
  }

  static String? area(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return null; // optional
    if (s.length < 2) return 'Area must be at least 2 characters';
    if (s.length > 50) return 'Area must be under 50 characters';
    if (!_placeChars.hasMatch(s)) return 'Area has invalid characters';
    return null;
  }

  static String? city(String? v) =>
      _name(v, 'City', required: false, min: 2, max: 50);

  static String? pincode(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return null; // optional
    if (!RegExp(r'^\d+$').hasMatch(s)) return 'Digits only';
    if (s.length != 6) return 'Pincode must be 6 digits';
    if (!_pincodeRx.hasMatch(s)) return 'Pincode cannot start with 0';
    return null;
  }

  static String? latLong(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return null; // optional
    final parts = s.split(',');
    if (parts.length != 2) return 'Use the format: latitude, longitude';
    final lat = double.tryParse(parts[0].trim());
    final lng = double.tryParse(parts[1].trim());
    if (lat == null || lng == null) {
      return 'Latitude and longitude must be numbers';
    }
    if (lat < -90 || lat > 90) return 'Latitude must be between -90 and 90';
    if (lng < -180 || lng > 180) {
      return 'Longitude must be between -180 and 180';
    }
    return null;
  }

  // ── Collection tab ──
  static String? slotDescription(String? v) {
    final s = (v ?? '').trim();
    if (s.length > 100) return 'Description must be under 100 characters';
    return null;
  }

  // ── Hashtags tab ──
  static String? tags(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return null; // optional
    final list =
        s.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (list.length > 15) return 'Maximum 15 tags allowed';
    final seen = <String>{};
    for (final t in list) {
      if (t.length < 2) return 'Tag "$t" is too short (min 2 characters)';
      if (t.length > 30) return 'Each tag must be under 30 characters';
      if (!_tagChars.hasMatch(t)) {
        return 'Tag "$t" has invalid characters (letters, numbers, - and _ only)';
      }
      if (!seen.add(t.toLowerCase())) return 'Duplicate tag: "$t"';
    }
    return null;
  }
}

class _UserFormSheet extends StatefulWidget {
  final String title;
  final AppUser? existingUser;
  final List<_Cluster> clusters;
  final List<_Cluster> purchaseClusters;
  final List<_Employee> employees;
  final String defaultStaffId;
  final String defaultStaffName;
  final UserFormSubmit onSubmit;

  const _UserFormSheet({
    required this.title,
    this.existingUser,
    required this.clusters,
    required this.purchaseClusters,
    required this.employees,
    required this.defaultStaffId,
    required this.defaultStaffName,
    required this.onSubmit,
  });

  @override
  State<_UserFormSheet> createState() => _UserFormSheetState();
}

class _UserFormSheetState extends State<_UserFormSheet>
    with SingleTickerProviderStateMixin {
  // Each tab/step has its own Form so we can validate independently and
  // jump the user straight to whichever step still needs attention.
  final List<GlobalKey<FormState>> _stepKeys = List.generate(
    _kFormSteps.length,
    (_) => GlobalKey<FormState>(),
  );

  // Tracks which tabs the user has actually visited, so optional tabs
  // (Collection / Hashtags / Other) don't show a "done" tick before the
  // user has ever opened them.
  final Set<int> _visitedSteps = {0};

  late final TabController _tabController;

  late final TextEditingController _firstName;
  late final TextEditingController _lastName;
  late final TextEditingController _tamilName;
  late final TextEditingController _mobile;
  late final TextEditingController _altMobile;
  late final TextEditingController _email;
  late final TextEditingController _address;
  late final TextEditingController _area;
  late final TextEditingController _city;
  late final TextEditingController _pincode;
  late final TextEditingController _latLong;
  late final TextEditingController _userProofId;
  late final TextEditingController _tags;
  late final TextEditingController _slotOneDesc;
  late final TextEditingController _slotTwoDesc;

  String? _selectedClusterId;
  String? _selectedClusterName;
  String? _selectedPurchaseClusterId;
  String? _selectedPurchaseClusterName;
  String _paymentMode = _kPaymentModeOptions.first;
  String _collectionDays = _kCollectionDayOptions.first;
  String _slotOne = _kSlotOptions.first;
  String _slotTwo = _kSlotOptions.first;
  String? _selectedStaffId;
  String? _selectedStaffName;
  late final TextEditingController _staffController;
  final FocusNode _staffFocusNode = FocusNode();

  final Map<String, bool> _roles = {for (final r in kRoleKeys) r: false};

  bool _isSubmitting = false;
  String? _formError;

  bool get _isEdit => widget.existingUser != null;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _kFormSteps.length, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) setState(() {});
    });

    final u = widget.existingUser;
    _firstName = TextEditingController(text: u?.firstName ?? '');
    _lastName = TextEditingController(text: u?.lastName ?? '');
    _tamilName = TextEditingController(text: u?.userTamilname ?? '');
    _mobile = TextEditingController(text: u?.mobileNumber ?? '');
    _altMobile = TextEditingController(text: u?.alterMobileNumber ?? '');
    _email = TextEditingController(text: u?.emailId ?? '');
    _address = TextEditingController(text: u?.address ?? '');
    _area = TextEditingController(text: u?.area ?? '');
    _city = TextEditingController(text: u?.city ?? '');
    _pincode = TextEditingController(text: u?.pincode ?? '');
    _latLong = TextEditingController(text: u?.latLong ?? '');
    _userProofId = TextEditingController(text: u?.userProofId ?? '');
    _tags = TextEditingController(text: u?.tags ?? '');
    _slotOneDesc = TextEditingController(text: u?.timeSlotOneDescription ?? '');
    _slotTwoDesc = TextEditingController(text: u?.timeSlotTwoDescription ?? '');

    for (final c in [_firstName, _lastName, _mobile, _email, _pincode]) {
      c.addListener(() => setState(() {}));
    }

    _selectedClusterId = u?.clusterId;
    _selectedClusterName = u?.clusterName;
    _selectedPurchaseClusterId = u?.purchaseClusterId;
    _selectedPurchaseClusterName = u?.purchaseClusterName;
    _paymentMode =
        _kPaymentModeOptions.contains(u?.paymentMode)
            ? u!.paymentMode!
            : _kPaymentModeOptions.first;
    _collectionDays =
        _kCollectionDayOptions.contains(u?.collectionDays)
            ? u!.collectionDays!
            : _kCollectionDayOptions.first;
    _slotOne =
        _kSlotOptions.contains(u?.collectionTimeSlotOne)
            ? u!.collectionTimeSlotOne!
            : _kSlotOptions.first;
    _slotTwo =
        _kSlotOptions.contains(u?.collectionTimeSlotTwo)
            ? u!.collectionTimeSlotTwo!
            : _kSlotOptions.first;
    _selectedStaffId = u?.addedStaffId ?? widget.defaultStaffId;
    _selectedStaffName = u?.addedStaffName ?? widget.defaultStaffName;
    _staffController = TextEditingController(text: _selectedStaffName ?? '');
    // The controller's text is not the source of truth for identity -
    // _selectedStaffId is. This listener's only job is to *invalidate* a
    // stale selection when the user edits the text away from the last
    // confirmed name (e.g. deletes a letter, or clears the field). It must
    // never try to re-resolve an id by matching text back against
    // widget.employees, because employee names are not guaranteed unique -
    // two staff members can share a display name, and a text match would
    // silently resolve to whichever of them happens to come first in the
    // list. Actual (re-)selection only ever happens through _selectStaff,
    // which sets the id directly from the tapped Employee object.
    _staffController.addListener(() {
      final text = _staffController.text;
      if (text != _selectedStaffName) {
        _selectedStaffId = null;
        _selectedStaffName = null;
      }
    });

    if (u != null) {
      for (final r in kRoleKeys) {
        _roles[r] = u.roles[r] ?? false;
      }
    }
  }

  // Single source of truth for staff selection. Pass null to clear.
  // Always sets id/name directly from the Employee object - never derives
  // identity by matching text, so duplicate staff names can't cause a
  // mis-resolved id.
  void _selectStaff(_Employee? e) {
    _selectedStaffId = e?.id;
    _selectedStaffName = e?.name;
    _staffController.value = TextEditingValue(
      text: e?.name ?? '',
      selection: TextSelection.collapsed(offset: (e?.name ?? '').length),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _firstName.dispose();
    _lastName.dispose();
    _tamilName.dispose();
    _mobile.dispose();
    _altMobile.dispose();
    _email.dispose();
    _address.dispose();
    _area.dispose();
    _city.dispose();
    _pincode.dispose();
    _latLong.dispose();
    _userProofId.dispose();
    _tags.dispose();
    _slotOneDesc.dispose();
    _slotTwoDesc.dispose();
    _staffController.dispose();
    _staffFocusNode.dispose();
    super.dispose();
  }

  // ── Per-step validity (used for the progress dots + step icons) ─────────

  bool get _basicValid =>
      _V.firstName(_firstName.text) == null &&
      _V.lastName(_lastName.text) == null;

  bool get _contactValid =>
      _V.mobile(_mobile.text) == null && _V.email(_email.text) == null;

  bool get _accountValid =>
      _selectedClusterId != null && _selectedClusterId!.isNotEmpty;

  bool _stepComplete(int index) {
    switch (index) {
      case 0:
        return _basicValid && _contactValid && _accountValid;
      default:
        // Remaining tabs have no required fields, so only show them as
        // "done" once the user has actually visited that tab.
        return _visitedSteps.contains(index);
    }
  }

  // ── Navigation between steps ──────────────────────────────────────────

  void _goTo(int index) {
    setState(() {
      _visitedSteps.add(index);
      _tabController.animateTo(index);
    });
  }

  void _goNext() {
    final i = _tabController.index;
    // Validate the current step before letting the user move on.
    if (!(_stepKeys[i].currentState?.validate() ?? true)) {
      return;
    }
    if (i < _kFormSteps.length - 1) {
      _goTo(i + 1);
    }
  }

  void _goBack() {
    final i = _tabController.index;
    if (i > 0) _goTo(i - 1);
  }

  // Returns the index of the first tab containing an invalid field, or null.
  int? _firstInvalidStep() {
    final isSupplier = _roles['supplier'] ?? false;

    final basicErrors = <String?>[
      _V.firstName(_firstName.text),
      _V.lastName(_lastName.text),
      _V.mobile(_mobile.text),
      _V.email(_email.text),
      _V.cluster(_selectedClusterId),
      _V.roles(_roles),
      if (isSupplier) _V.purchaseCluster(_selectedPurchaseClusterId),
      _V.altMobile(_altMobile.text, primary: _mobile.text),
      _V.tamilName(_tamilName.text),
      _V.staff(_staffController.text, _selectedStaffId),
      _V.proofId(_userProofId.text),
    ];
    final locationErrors = <String?>[
      _V.address(_address.text),
      _V.area(_area.text),
      _V.city(_city.text),
      _V.pincode(_pincode.text),
      _V.latLong(_latLong.text),
    ];
    final collectionErrors = <String?>[
      _V.slotDescription(_slotOneDesc.text),
      _V.slotDescription(_slotTwoDesc.text),
    ];
    final tagErrors = <String?>[_V.tags(_tags.text)];

    final perStep = [basicErrors, locationErrors, collectionErrors, tagErrors];
    for (var i = 0; i < perStep.length; i++) {
      if (perStep[i].any((e) => e != null)) return i;
    }
    return null;
  }

  // ── Submit ────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    // Validate every step straight from the controllers (not from the Form
    // widgets) because TabBarView only keeps nearby tabs mounted, so a
    // Form's currentState can be null for tabs the user has moved away from.
    final badStep = _firstInvalidStep();
    if (badStep != null) {
      _goTo(badStep);
      // Once the tab is on screen, run its Form validation so the red
      // error text appears under the offending fields.
      Future.delayed(const Duration(milliseconds: 350), () {
        if (mounted) _stepKeys[badStep].currentState?.validate();
      });
      _showFieldSnack(
        'Please fix the highlighted fields in ${_kFormSteps[badStep].label}',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    final values = <String, dynamic>{
      'first_name': _firstName.text.trim(),
      'last_name': _lastName.text.trim(),
      'user_tamilname': _tamilName.text.trim(),
      'mobile_number': _mobile.text.trim(),
      'alter_mobile_number': _altMobile.text.trim(),
      'email_id': _email.text.trim(),
      'address': _address.text.trim(),
      'area': _area.text.trim(),
      'city': _city.text.trim(),
      'pincode': _pincode.text.trim(),
      'lat_long': _latLong.text.trim(),
      'user_proof_id': _userProofId.text.trim(),
      'cluster_id': _selectedClusterId ?? '',
      'cluster_name': _selectedClusterName ?? '',
      'purchase_cluster_id':
          (_roles['supplier'] ?? false)
              ? (_selectedPurchaseClusterId ?? '')
              : '',
      'purchase_cluster_name':
          (_roles['supplier'] ?? false)
              ? (_selectedPurchaseClusterName ?? '')
              : '',
      'tags': _tags.text.trim(),
      'payment_mode': _paymentMode,
      'collection_days': _collectionDays,
      'collection_time_slot_one': _slotOne,
      'collection_time_slot_two': _slotTwo,
      'time_slot_one_description': _slotOneDesc.text.trim(),
      'time_slot_two_description': _slotTwoDesc.text.trim(),
      'added_staff_id': _selectedStaffId,
      'added_staff_name': _selectedStaffName,
      ..._roles,
    };

    try {
      final ok = await widget.onSubmit(values);
      if (ok && mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  _isEdit
                      ? 'User updated successfully!'
                      : 'User created successfully!',
                ),
              ],
            ),
            backgroundColor: _kSuccess,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } catch (e) {
      setState(() => _formError = e.toString());
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showFieldSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: _kWarning,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.94,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder:
          (_, scrollController) => Container(
            decoration: BoxDecoration(
              color: _kWhite,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 30,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: _kBorder,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  _buildHeader(),
                  _buildStepToggle(),
                  if (_formError != null) _buildFormError(),
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _stepScaffold(0, _buildBasicStep()),
                        _stepScaffold(1, _buildLocationStep()),
                        _stepScaffold(2, _buildCollectionStep()),
                        _stepScaffold(3, _buildHashtagsStep()),
                      ],
                    ),
                  ),
                  _buildFooter(),
                ],
              ),
            ),
          ),
    );
  }

  Widget _buildHeader() => Container(
    padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _kBorder, width: 1)),
    ),
    child: Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(15),
            boxShadow: [
              BoxShadow(
                color: _kPrimary.withOpacity(0.35),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            _isEdit ? Icons.edit_rounded : Icons.person_add_alt_1_rounded,
            color: Colors.white,
            size: 21,
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Step ${_tabController.index + 1}/${_kFormSteps.length}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: _kPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _kFormSteps[_tabController.index].label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _kSubtext,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        _DetailCloseButton(onTap: () => Navigator.pop(context)),
      ],
    ),
  );

  Widget _buildStepToggle() {
    final total = _kFormSteps.length;
    final current = _tabController.index;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: List.generate(total, (i) {
          final step = _kFormSteps[i];
          final active = i == current;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i < total - 1 ? 8 : 0),
              child: GestureDetector(
                onTap: () {
                  _stepKeys[_tabController.index].currentState?.validate();
                  _goTo(i);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    gradient:
                        active
                            ? const LinearGradient(
                              colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                            : null,
                    color: active ? null : _kBg,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: active ? Colors.transparent : _kBorder,
                      width: 1,
                    ),
                    boxShadow:
                        active
                            ? [
                              BoxShadow(
                                color: _kPrimary.withOpacity(0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ]
                            : null,
                  ),
                  child: Text(
                    step.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: active ? Colors.white : _kInk,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildFormError() => Container(
    margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: _kDanger.withOpacity(0.07),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _kDanger.withOpacity(0.22)),
    ),
    child: Row(
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _kDanger.withOpacity(0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            Icons.priority_high_rounded,
            color: _kDanger,
            size: 16,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            _formError!,
            style: const TextStyle(
              color: _kDanger,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildFooter() {
    final isFirst = _tabController.index == 0;
    final isLast = _tabController.index == _kFormSteps.length - 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration: BoxDecoration(
        color: _kWhite,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _OutlineBtn(
              label: isFirst ? 'Cancel' : 'Back',
              icon: isFirst ? Icons.close_rounded : Icons.arrow_back_rounded,
              onTap: isFirst ? () => Navigator.pop(context) : _goBack,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child:
                isLast
                    ? _PrimaryBtn(
                      label: _isEdit ? 'Update user' : 'Save user',
                      icon: Icons.check_rounded,
                      isLoading: _isSubmitting,
                      onTap: _isSubmitting ? null : _submit,
                    )
                    : _PrimaryBtn(
                      label:
                          'Next: ${_kFormSteps[_tabController.index + 1].label}',
                      icon: Icons.arrow_forward_rounded,
                      isLoading: false,
                      onTap: _goNext,
                    ),
          ),
        ],
      ),
    );
  }

  // ── Step scaffold (wraps each tab's content in its own Form) ─────────

  Widget _stepScaffold(int index, Widget child) => Form(
    key: _stepKeys[index],
    autovalidateMode: AutovalidateMode.onUserInteraction,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      children: [child],
    ),
  );

  // ── STEP 1 — Basic information ────────────────────────────────────────

  // ── TAB 1 — Basic ────────────────────────────────────────────────────

  Widget _buildBasicStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _textField(
        _firstName,
        'First name',
        icon: Icons.person_outline_rounded,
        required: true,
        maxLength: 50,
        inputFormatters: _V.nameFormatters,
        validator: _V.firstName,
      ),
      _textField(
        _lastName,
        'Last name',
        icon: Icons.person_outline_rounded,
        required: true,
        maxLength: 50,
        inputFormatters: _V.nameFormatters,
        validator: _V.lastName,
      ),
      _textField(
        _mobile,
        'Mobile number',
        icon: Icons.phone_iphone_rounded,
        required: true,
        keyboardType: TextInputType.phone,
        maxLength: 10,
        inputFormatters: _V.digitsFormatters,
        validator: _V.mobile,
      ),
      _textField(
        _email,
        'Email ID',
        icon: Icons.email_outlined,
        keyboardType: TextInputType.emailAddress,
        maxLength: 100,
        validator: _V.email,
      ),
      _clusterDropdown(),
      const SizedBox(height: 4),
      _rolesSection(),
      const SizedBox(height: 16),
      if (_roles['supplier'] ?? false) ...[_purchaseClusterDropdown()],
      _textField(
        _altMobile,
        'Alternate mobile number',
        icon: Icons.phone_forwarded_rounded,
        keyboardType: TextInputType.phone,
        maxLength: 10,
        inputFormatters: _V.digitsFormatters,
        validator: (v) => _V.altMobile(v, primary: _mobile.text),
      ),
      _textField(
        _tamilName,
        'Tamil name (optional)',
        icon: Icons.translate_rounded,
        maxLength: 60,
        inputFormatters: _V.nameFormatters,
        validator: _V.tamilName,
      ),
      _staffDropdown(),
      _textField(
        _userProofId,
        'User proof ID',
        icon: Icons.badge_outlined,
        maxLength: 25,
        inputFormatters: _V.proofFormatters,
        validator: _V.proofId,
      ),
    ],
  );

  // Roles block wrapped in a FormField so "at least one role" can be
  // validated and shown as an error message like the other fields.
  Widget _rolesSection() => FormField<bool>(
    initialValue: _roles.values.any((e) => e),
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: (_) => _V.roles(_roles),
    builder: (state) {
      void changed() {
        setState(() {});
        state.didChange(_roles.values.any((e) => e));
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'User roles *',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _kSubtext,
                ),
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: () {
                      for (final r in kRoleKeys) {
                        _roles[r] = true;
                      }
                      changed();
                    },
                    child: const Text(
                      'Select all',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      for (final r in kRoleKeys) {
                        _roles[r] = false;
                      }
                      changed();
                    },
                    child: const Text(
                      'Clear all',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          _rolesGrid(_orderedRoleKeysForGrid(), onChanged: changed),
          if (state.hasError)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(
                state.errorText!,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _kDanger,
                ),
              ),
            ),
        ],
      );
    },
  );

  // Customer & supplier are the two most common roles, so show them first
  // in the grid (first row). Everything else keeps its usual order. This
  // only affects the order shown in this form - it doesn't touch the
  // shared `kRoleKeys` list used elsewhere (e.g. role badges).
  List<String> _orderedRoleKeysForGrid() {
    const priority = ['customer', 'supplier'];
    final rest = kRoleKeys.where((r) => !priority.contains(r)).toList();
    return [...priority.where(kRoleKeys.contains), ...rest];
  }

  String _initialsFor(String f, String l) {
    final a = f.trim().isNotEmpty ? f.trim()[0] : '';
    final b = l.trim().isNotEmpty ? l.trim()[0] : '';
    final initials = '$a$b'.toUpperCase();
    return initials.isEmpty ? '?' : initials;
  }

  // ── TAB 2 — Location ─────────────────────────────────────────────────

  Widget _buildLocationStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _textField(
        _address,
        'Address',
        icon: Icons.home_outlined,
        maxLines: 2,
        maxLength: 200,
        validator: _V.address,
      ),
      _textField(
        _area,
        'Area',
        icon: Icons.map_outlined,
        maxLength: 50,
        validator: _V.area,
      ),
      _textField(
        _city,
        'City',
        icon: Icons.location_city_rounded,
        maxLength: 50,
        inputFormatters: _V.nameFormatters,
        validator: _V.city,
      ),
      _textField(
        _pincode,
        'Pincode',
        icon: Icons.local_post_office_outlined,
        keyboardType: TextInputType.number,
        maxLength: 6,
        inputFormatters: _V.digitsFormatters,
        validator: _V.pincode,
      ),
      _textField(
        _latLong,
        'Lat, long',
        icon: Icons.my_location_rounded,
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
          signed: true,
        ),
        maxLength: 40,
        inputFormatters: _V.latLongFormatters,
        validator: _V.latLong,
      ),
    ],
  );

  // ── TAB 3 — Collection ───────────────────────────────────────────────

  Widget _buildCollectionStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _dropdownMapped(
        label: 'Payment mode',
        icon: Icons.payments_outlined,
        value: _paymentMode,
        options: _kPaymentModeOptions,
        labels: _kPaymentModeLabels,
        onChanged: (v) => setState(() => _paymentMode = v),
      ),
      _dropdown(
        label: 'Collection day',
        icon: Icons.event_repeat_rounded,
        value: _collectionDays,
        options: _kCollectionDayOptions,
        onChanged: (v) => setState(() => _collectionDays = v),
      ),
      const SizedBox(height: 4),
      _dropdown(
        label: 'Time slot 1',
        icon: Icons.schedule_rounded,
        value: _slotOne,
        options: _kSlotOptions,
        onChanged: (v) => setState(() => _slotOne = v),
      ),
      _textField(
        _slotOneDesc,
        'Time slot 1 description',
        icon: Icons.notes_rounded,
        maxLength: 100,
        validator: _V.slotDescription,
      ),
      _dropdown(
        label: 'Time slot 2',
        icon: Icons.schedule_rounded,
        value: _slotTwo,
        options: _kSlotOptions,
        onChanged: (v) => setState(() => _slotTwo = v),
      ),
      _textField(
        _slotTwoDesc,
        'Time slot 2 description',
        icon: Icons.notes_rounded,
        maxLength: 100,
        validator: _V.slotDescription,
      ),
    ],
  );

  // ── TAB 4 — Hashtags ────────────────────────────────────────────────

  void _toggleTagSuggestion(String tag) {
    final existing =
        _tags.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();

    final idx = existing.indexWhere(
      (e) => e.toLowerCase() == tag.toLowerCase(),
    );
    if (idx >= 0) {
      existing.removeAt(idx); // already added -> tap again to remove it
    } else {
      existing.add(tag);
    }

    final newText = existing.join(', ');
    _tags.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length),
    );
    setState(() {});
  }

  Widget _buildHashtagsStep() {
    final selected =
        _tags.text
            .split(',')
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _textField(
          _tags,
          'Tags',
          icon: Icons.sell_outlined,
          maxLines: 2,
          maxLength: 300,
          validator: _V.tags,
          onChanged: (_) => setState(() {}), // refresh chips as user types
        ),
        const SizedBox(height: 4),
        const Text(
          'Quick add',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: _kSubtext,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFAFBFD),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kBorder),
          ),
          child: Wrap(
            alignment: WrapAlignment.start,
            runAlignment: WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children:
                _kTagSuggestions.map((tag) {
                  final isSelected = selected.contains(tag.toLowerCase());
                  return GestureDetector(
                    onTap: () => _toggleTagSuggestion(tag),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color:
                            isSelected ? _kPrimary.withOpacity(0.12) : _kWhite,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected ? _kPrimary : _kBorder,
                          width: isSelected ? 1.3 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isSelected) ...[
                            Icon(
                              Icons.check_circle_rounded,
                              size: 14,
                              color: _kPrimary,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            tag,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isSelected ? _kPrimary : _kInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
          ),
        ),
      ],
    );
  }

  // ── Shared small UI helpers ───────────────────────────────────────────

  Widget _choiceChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: selected ? _kPrimary : _kBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: selected ? _kPrimary : _kBorder),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : _kInk,
        ),
      ),
    ),
  );

  static const double _kFieldRadius = 14.0;

  Widget _fieldIcon(IconData icon, {bool active = false}) => Container(
    margin: const EdgeInsets.only(left: 4, right: 8),
    width: 30,
    height: 30,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: active ? _kPrimary.withOpacity(0.12) : _kBorder.withOpacity(0.5),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Icon(icon, size: 16, color: active ? _kPrimary : _kSubtext),
  );

  Widget _textField(
    TextEditingController controller,
    String label, {
    IconData? icon,
    bool required = false,
    int maxLines = 1,
    int? maxLength,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
    List<TextInputFormatter>? inputFormatters,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      cursorColor: _kPrimary,
      style: const TextStyle(
        fontSize: 14,
        color: _kInk,
        fontWeight: FontWeight.w500,
      ),
      validator:
          validator ??
          (required
              ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
              : null),
      decoration: InputDecoration(
        labelText: required ? '$label *' : label,
        labelStyle: const TextStyle(
          fontSize: 13,
          color: _kSubtext,
          fontWeight: FontWeight.w600,
        ),
        floatingLabelStyle: const TextStyle(
          fontSize: 13,
          color: _kPrimary,
          fontWeight: FontWeight.w700,
        ),
        prefixIcon: icon == null ? null : _fieldIcon(icon),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        counterText: '',
        filled: true,
        fillColor: const Color(0xFFFAFBFD),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kFieldRadius),
          borderSide: const BorderSide(color: _kBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kFieldRadius),
          borderSide: const BorderSide(color: _kBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kFieldRadius),
          borderSide: const BorderSide(color: _kPrimary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kFieldRadius),
          borderSide: const BorderSide(color: _kDanger, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kFieldRadius),
          borderSide: const BorderSide(color: _kDanger, width: 1.6),
        ),
        errorStyle: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );

  InputDecoration _dropdownDecoration(String label, IconData? icon) =>
      InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          fontSize: 13,
          color: _kSubtext,
          fontWeight: FontWeight.w600,
        ),
        floatingLabelStyle: const TextStyle(
          fontSize: 13,
          color: _kPrimary,
          fontWeight: FontWeight.w700,
        ),
        prefixIcon: icon == null ? null : _fieldIcon(icon),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        filled: true,
        fillColor: const Color(0xFFFAFBFD),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kFieldRadius),
          borderSide: const BorderSide(color: _kBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kFieldRadius),
          borderSide: const BorderSide(color: _kBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kFieldRadius),
          borderSide: const BorderSide(color: _kPrimary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kFieldRadius),
          borderSide: const BorderSide(color: _kDanger, width: 1.2),
        ),
      );

  Widget _dropdownMapped({
    required String label,
    required String value,
    required List<String> options,
    required Map<String, String> labels,
    required ValueChanged<String> onChanged,
    IconData? icon,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: DropdownButtonFormField<String>(
      value: options.contains(value) ? value : options.first,
      icon: const Icon(Icons.expand_more_rounded, color: _kSubtext),
      borderRadius: BorderRadius.circular(_kFieldRadius),
      items:
          options
              .map(
                (o) => DropdownMenuItem(
                  value: o,
                  child: Text(
                    labels[o] ?? o,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              )
              .toList(),
      onChanged: (v) => onChanged(v ?? options.first),
      style: const TextStyle(
        fontSize: 14,
        color: _kInk,
        fontWeight: FontWeight.w500,
      ),
      decoration: _dropdownDecoration(label, icon),
    ),
  );

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> options,
    required ValueChanged<String> onChanged,
    IconData? icon,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: DropdownButtonFormField<String>(
      value: options.contains(value) ? value : options.first,
      icon: const Icon(Icons.expand_more_rounded, color: _kSubtext),
      borderRadius: BorderRadius.circular(_kFieldRadius),
      items:
          options
              .map(
                (o) => DropdownMenuItem(
                  value: o,
                  child: Text(
                    o,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              )
              .toList(),
      onChanged: (v) => onChanged(v ?? options.first),
      style: const TextStyle(
        fontSize: 14,
        color: _kInk,
        fontWeight: FontWeight.w500,
      ),
      decoration: _dropdownDecoration(label, icon),
    ),
  );

  Widget _clusterDropdown() => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: DropdownButtonFormField<String>(
      value:
          widget.clusters.any((c) => c.id == _selectedClusterId)
              ? _selectedClusterId
              : null,
      icon: const Icon(Icons.expand_more_rounded, color: _kSubtext),
      borderRadius: BorderRadius.circular(_kFieldRadius),
      items:
          widget.clusters
              .map(
                (c) => DropdownMenuItem(
                  value: c.id,
                  child: Text(
                    c.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              )
              .toList(),
      onChanged: (id) {
        final cluster = widget.clusters.firstWhere(
          (c) => c.id == id,
          orElse: () => _Cluster(id: '', name: ''),
        );
        setState(() {
          _selectedClusterId = cluster.id;
          _selectedClusterName = cluster.name;
        });
      },
      validator: _V.cluster,
      style: const TextStyle(
        fontSize: 14,
        color: _kInk,
        fontWeight: FontWeight.w500,
      ),
      decoration: _dropdownDecoration('Cluster *', Icons.hub_outlined),
    ),
  );

  // Only shown once the "Supplier" role is checked - purchase cluster is
  // meaningless for any other role.
  Widget _purchaseClusterDropdown() => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: DropdownButtonFormField<String>(
      value:
          widget.purchaseClusters.any((c) => c.id == _selectedPurchaseClusterId)
              ? _selectedPurchaseClusterId
              : null,
      icon: const Icon(Icons.expand_more_rounded, color: _kSubtext),
      borderRadius: BorderRadius.circular(_kFieldRadius),
      items:
          widget.purchaseClusters
              .map(
                (c) => DropdownMenuItem(
                  value: c.id,
                  child: Text(
                    c.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              )
              .toList(),
      onChanged: (id) {
        final cluster = widget.purchaseClusters.firstWhere(
          (c) => c.id == id,
          orElse: () => _Cluster(id: '', name: ''),
        );
        setState(() {
          _selectedPurchaseClusterId = cluster.id;
          _selectedPurchaseClusterName = cluster.name;
        });
      },
      validator: (v) {
        if (!(_roles['supplier'] ?? false)) return null;
        return _V.purchaseCluster(v);
      },
      style: const TextStyle(
        fontSize: 14,
        color: _kInk,
        fontWeight: FontWeight.w500,
      ),
      decoration: _dropdownDecoration(
        'Purchase cluster *',
        Icons.storefront_outlined,
      ),
    ),
  );

  Widget _staffDropdown() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: AnimatedBuilder(
      // Rebuilds only this small widget (not the whole form) whenever the
      // text or focus state changes.
      animation: Listenable.merge([_staffController, _staffFocusNode]),
      builder: (context, _) {
        final text = _staffController.text;
        final query = text.trim().toLowerCase();
        final filtered =
            query.isEmpty
                ? widget.employees
                : widget.employees
                    .where((e) => e.name.toLowerCase().contains(query))
                    .toList();
        final hasMatch = _selectedStaffId != null && _selectedStaffName == text;
        final showList = _staffFocusNode.hasFocus;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _staffController,
              focusNode: _staffFocusNode,
              validator:
                  (_) => _V.staff(_staffController.text, _selectedStaffId),
              style: const TextStyle(
                fontSize: 14,
                color: _kInk,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                labelText: 'Added by staff',
                labelStyle: const TextStyle(
                  fontSize: 13,
                  color: _kSubtext,
                  fontWeight: FontWeight.w600,
                ),
                floatingLabelStyle: const TextStyle(
                  fontSize: 13,
                  color: _kPrimary,
                  fontWeight: FontWeight.w700,
                ),
                hintText: 'Tap to search staff name',
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kFieldRadius),
                  borderSide: const BorderSide(color: _kDanger, width: 1.2),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kFieldRadius),
                  borderSide: const BorderSide(color: _kDanger, width: 1.6),
                ),
                errorStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
                hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
                prefixIcon: _fieldIcon(
                  Icons.support_agent_rounded,
                  active: _staffFocusNode.hasFocus,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 0,
                  minHeight: 0,
                ),
                suffixIcon:
                    text.isEmpty
                        ? const Icon(
                          Icons.expand_more_rounded,
                          color: _kSubtext,
                        )
                        : (hasMatch
                            ? const Icon(
                              Icons.check_circle_rounded,
                              size: 18,
                              color: _kSuccess,
                            )
                            : IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: _kSubtext,
                              ),
                              onPressed:
                                  () => setState(() => _selectStaff(null)),
                            )),
                filled: true,
                fillColor: const Color(0xFFFAFBFD),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kFieldRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kFieldRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kFieldRadius),
                  borderSide: const BorderSide(color: _kPrimary, width: 1.6),
                ),
              ),
            ),
            if (showList)
              Container(
                margin: const EdgeInsets.only(top: 8),
                constraints: const BoxConstraints(maxHeight: 220),
                decoration: BoxDecoration(
                  color: _kWhite,
                  border: Border.all(color: _kBorder),
                  borderRadius: BorderRadius.circular(_kFieldRadius),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child:
                    filtered.isEmpty
                        ? const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          child: Text(
                            'No matching staff',
                            style: TextStyle(fontSize: 13, color: _kSubtext),
                          ),
                        )
                        : ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          shrinkWrap: true,
                          itemCount: filtered.length,
                          itemBuilder: (context, i) {
                            final e = filtered[i];
                            // Wrapped in Focus(canRequestFocus: false) so
                            // tapping this tile does NOT steal focus away
                            // from the staff TextField. If it did, the
                            // AnimatedBuilder above (which listens to
                            // _staffFocusNode) would immediately rebuild
                            // with showList=false and rip this ListTile out
                            // of the tree before its onTap ever fired -
                            // which is why the tap used to silently do
                            // nothing.
                            return Focus(
                              canRequestFocus: false,
                              skipTraversal: true,
                              child: ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                leading: Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: _kPrimary.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.person_outline_rounded,
                                    size: 15,
                                    color: _kPrimary,
                                  ),
                                ),
                                title: Text(
                                  e.name,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _kInk,
                                  ),
                                ),
                                onTap: () {
                                  // _selectStaff is the single place that
                                  // writes _selectedStaffId/_selectedStaffName
                                  // and the controller text together, using
                                  // the tapped Employee's id directly (never
                                  // re-resolved from text), so duplicate
                                  // staff names can't cause a mismatch.
                                  //
                                  // IMPORTANT: update the controller/state
                                  // first and unfocus on the *next* frame.
                                  // Calling unfocus() in the same tick as
                                  // setting controller.text races with the
                                  // platform text-input channel closing the
                                  // connection, which can silently revert
                                  // the field back to its previous value -
                                  // that's why the selected name sometimes
                                  // failed to show up.
                                  setState(() => _selectStaff(e));
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (mounted) _staffFocusNode.unfocus();
                                  });
                                },
                              ),
                            );
                          },
                        ),
              ),
          ],
        );
      },
    ),
  );

  Widget _rolesGrid(List<String> roleKeys, {VoidCallback? onChanged}) =>
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 3.0,
        children:
            roleKeys.map((role) {
              final selected = _roles[role] ?? false;
              return GestureDetector(
                onTap: () {
                  _roles[role] = !selected;
                  if (onChanged != null) {
                    onChanged();
                  } else {
                    setState(() {});
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color:
                        selected
                            ? _kPrimary.withOpacity(0.08)
                            : const Color(0xFFFAFBFD),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? _kPrimary : _kBorder,
                      width: selected ? 1.4 : 1,
                    ),
                    boxShadow:
                        selected
                            ? [
                              BoxShadow(
                                color: _kPrimary.withOpacity(0.12),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ]
                            : null,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selected
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        size: 19,
                        color: selected ? _kPrimary : _kSubtext,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          kRoleLabels[role] ?? role,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: selected ? _kPrimary : _kInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPER WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _OutlineBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const _OutlineBtn({required this.label, required this.icon, this.onTap});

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
          Icon(icon, size: 16, color: _kSubtext),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _kInk,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PrimaryBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isLoading;
  final VoidCallback? onTap;

  const _PrimaryBtn({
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
        color: onTap == null ? _kGrayLight : null,
        borderRadius: BorderRadius.circular(14),
        boxShadow:
            onTap == null
                ? []
                : [
                  BoxShadow(
                    color: _kPrimary.withOpacity(0.35),
                    blurRadius: 12,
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
                      color: onTap == null ? _kSubtext : Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    icon,
                    size: 16,
                    color: onTap == null ? _kSubtext : Colors.white,
                  ),
                ],
              ),
    ),
  );
}
