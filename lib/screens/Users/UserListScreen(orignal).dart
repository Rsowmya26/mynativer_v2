import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import 'UserSubscriptionScreen.dart';
import 'UserCallLogScreen.dart';
import '../Collection/add_collection_screen.dart';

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

class _UserListScreenState extends State<UserListScreen> {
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
    await Future.wait([_fetchClusters(), _fetchEmployees()]);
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
  // API: FETCH EMPLOYEES (for "added staff" picker)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchEmployees() async {
    try {
      final data = await _api.callApi(requestTag: 'get_employees', vcon: {});
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['employees'] as List? ?? [];
        if (mounted) {
          setState(() {
            _employees = list.map((e) => _Employee.fromJson(e)).toList();
          });
        }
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

  void _openManageSubscription(AppUser user) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => UserSubscriptionScreen(
              userId: user.userId,
              userName: user.fullName,
              mobileNumber: user.mobileNumber,
            ),
      ),
    );
  }

  void _openAddCallLog(AppUser user) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => UserCallLogScreen(
              userId: user.userId,
              userName: user.fullName,
              mobileNumber: user.mobileNumber,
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
                  onManageSubscription:
                      () => _openManageSubscription(_users[i]),
                  onAddCallLog: () => _openAddCallLog(_users[i]),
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
  final VoidCallback onManageSubscription;
  final VoidCallback onAddCallLog;

  const _UserCard({
    required this.user,
    required this.isAdmin,
    required this.onTap,
    required this.onView,
    required this.onEdit,
    required this.onManageSubscription,
    required this.onAddCallLog,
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
                      const Expanded(
                        child: Text(
                          'Tap card to add collection',
                          style: TextStyle(
                            fontSize: 11,
                            color: _kSubtext,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      _IconAction(
                        icon: Icons.visibility_rounded,
                        color: _kInfo,
                        tooltip: 'View details',
                        onTap: onView,
                      ),
                      const SizedBox(width: 8),
                      if (isAdmin) ...[
                        _IconAction(
                          icon: Icons.edit_rounded,
                          color: _kPrimary,
                          tooltip: 'Edit user',
                          onTap: onEdit,
                        ),
                        const SizedBox(width: 8),
                        _IconAction(
                          icon: Icons.shopping_cart_rounded,
                          color: _kSuccess,
                          tooltip: 'Manage subscription',
                          onTap: onManageSubscription,
                        ),
                        const SizedBox(width: 8),
                      ],
                      _IconAction(
                        icon: Icons.support_agent_rounded,
                        color: _kWarning,
                        tooltip: 'Add call log',
                        onTap: onAddCallLog,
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
          _detailRow('Tags', user.tags ?? '-'),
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
  final IconData icon;
  _FormStep(this.label, this.icon);
}

final List<_FormStep> _kFormSteps = [
  _FormStep('Basic', Icons.person_rounded),
  _FormStep('Location', Icons.location_on_rounded),
  _FormStep('Collection', Icons.event_repeat_rounded),
  _FormStep('Other', Icons.info_outline_rounded),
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

class _UserFormSheet extends StatefulWidget {
  final String title;
  final AppUser? existingUser;
  final List<_Cluster> clusters;
  final List<_Employee> employees;
  final String defaultStaffId;
  final String defaultStaffName;
  final UserFormSubmit onSubmit;

  const _UserFormSheet({
    required this.title,
    this.existingUser,
    required this.clusters,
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
    4,
    (_) => GlobalKey<FormState>(),
  );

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
  String _paymentMode = _kPaymentModeOptions.first;
  String _collectionDays = _kCollectionDayOptions.first;
  String _slotOne = _kSlotOptions.first;
  String _slotTwo = _kSlotOptions.first;
  String? _selectedStaffId;
  String? _selectedStaffName;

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

    if (u != null) {
      for (final r in kRoleKeys) {
        _roles[r] = u.roles[r] ?? false;
      }
    }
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
    super.dispose();
  }

  // ── Per-step validity (used for the progress dots + step icons) ─────────

  bool get _basicValid =>
      _firstName.text.trim().isNotEmpty && _lastName.text.trim().isNotEmpty;

  bool get _contactValid {
    final mobileOk = _mobile.text.trim().length >= 10;
    final emailOk = _email.text.trim().isEmpty || _email.text.contains('@');
    return mobileOk && emailOk;
  }

  bool get _accountValid =>
      _selectedClusterId != null && _selectedClusterId!.isNotEmpty;

  bool _stepComplete(int index) {
    switch (index) {
      case 0:
        return _basicValid && _contactValid;
      case 1:
        return _accountValid;
      default:
        return true;
    }
  }

  // ── Navigation between steps ──────────────────────────────────────────

  void _goTo(int index) {
    setState(() => _tabController.animateTo(index));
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

  // ── Submit ────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    // Validate every step; jump to the first one with a problem.
    for (var i = 0; i < _stepKeys.length; i++) {
      final state = _stepKeys[i].currentState;
      if (state != null && !state.validate()) {
        _goTo(i);
        _showFieldSnack(
          'Please fix the highlighted fields in '
          '${_kFormSteps[i].label}',
        );
        return;
      }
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
                _buildHeader(),
                _buildProgressBar(),
                if (_formError != null) _buildFormError(),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _stepScaffold(0, _buildBasicStep()),
                      _stepScaffold(1, _buildLocationStep()),
                      _stepScaffold(2, _buildCollectionStep()),
                      _stepScaffold(3, _buildOtherStep()),
                    ],
                  ),
                ),
                _buildFooter(),
              ],
            ),
          ),
    );
  }

  Widget _buildHeader() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            _isEdit ? Icons.edit_rounded : Icons.person_add_alt_1_rounded,
            color: _kPrimary,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _kFormSteps[_tabController.index].label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _kPrimary,
                ),
              ),
            ],
          ),
        ),
        _DetailCloseButton(onTap: () => Navigator.pop(context)),
      ],
    ),
  );

  Widget _buildProgressBar() {
    final total = _kFormSteps.length;
    final current = _tabController.index;
    final progress = (current + 1) / total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(
        children: [
          Row(
            children: List.generate(total, (i) {
              final done = i < current;
              final active = i == current;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    _stepKeys[_tabController.index].currentState?.validate();
                    _goTo(i);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 4,
                    margin: EdgeInsets.only(right: i < total - 1 ? 4 : 0),
                    decoration: BoxDecoration(
                      color: done || active ? _kPrimary : _kBorder,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(total, (i) {
              final label = _kFormSteps[i].label;
              final active = i == _tabController.index;
              final done = i < _tabController.index;
              return Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color:
                      active
                          ? _kPrimary
                          : (done ? _kPrimary.withOpacity(0.5) : _kSubtext),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildFormError() => Container(
    margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: _kDanger.withOpacity(0.08),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _kDanger.withOpacity(0.2)),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline_rounded, color: _kDanger, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _formError!,
            style: const TextStyle(color: _kDanger, fontSize: 12.5),
          ),
        ),
      ],
    ),
  );

  Widget _buildFooter() {
    final isFirst = _tabController.index == 0;
    final isLast = _tabController.index == _kFormSteps.length - 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      decoration: const BoxDecoration(
        color: _kWhite,
        border: Border(top: BorderSide(color: _kBorder)),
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
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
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
      ),
      _textField(
        _lastName,
        'Last name',
        icon: Icons.person_outline_rounded,
        required: true,
      ),
      _textField(
        _tamilName,
        'Tamil name (optional)',
        icon: Icons.translate_rounded,
      ),
      _textField(
        _mobile,
        'Mobile number',
        icon: Icons.phone_iphone_rounded,
        required: true,
        keyboardType: TextInputType.phone,
        maxLength: 10,
        validator: (v) {
          final s = (v ?? '').trim();
          if (s.isEmpty) return 'Required';
          if (s.length < 10) return 'Enter a valid 10-digit number';
          return null;
        },
      ),
      _textField(
        _altMobile,
        'Alternate mobile number',
        icon: Icons.phone_forwarded_rounded,
        keyboardType: TextInputType.phone,
        maxLength: 10,
      ),
      _textField(
        _email,
        'Email ID',
        icon: Icons.email_outlined,
        keyboardType: TextInputType.emailAddress,
        validator: (v) {
          final s = (v ?? '').trim();
          if (s.isEmpty) return null;
          if (!s.contains('@') || !s.contains('.')) {
            return 'Enter a valid email address';
          }
          return null;
        },
      ),
    ],
  );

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
      _clusterDropdown(),
      _textField(_address, 'Address', icon: Icons.home_outlined, maxLines: 2),
      _textField(_area, 'Area', icon: Icons.map_outlined),
      _textField(_city, 'City', icon: Icons.location_city_rounded),
      _textField(
        _pincode,
        'Pincode',
        icon: Icons.local_post_office_outlined,
        keyboardType: TextInputType.number,
        maxLength: 6,
        validator: (v) {
          final s = (v ?? '').trim();
          if (s.isNotEmpty && s.length != 6) return 'Should be 6 digits';
          return null;
        },
      ),
      _textField(_latLong, 'Lat, long', icon: Icons.my_location_rounded),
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
      ),
    ],
  );

  // ── TAB 4 — Other ────────────────────────────────────────────────────

  Widget _buildOtherStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _textField(_userProofId, 'User proof ID', icon: Icons.badge_outlined),
        _textField(_tags, 'Tags', icon: Icons.sell_outlined),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'User roles',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _kSubtext,
              ),
            ),
            Row(
              children: [
                TextButton(
                  onPressed:
                      () => setState(() {
                        for (final r in kRoleKeys) {
                          _roles[r] = true;
                        }
                      }),
                  child: const Text(
                    'Select all',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed:
                      () => setState(() {
                        for (final r in kRoleKeys) {
                          _roles[r] = false;
                        }
                      }),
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
        _rolesGrid(kRoleKeys),
        const SizedBox(height: 16),
        _staffDropdown(),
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

  Widget _textField(
    TextEditingController controller,
    String label, {
    IconData? icon,
    bool required = false,
    int maxLines = 1,
    int? maxLength,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      style: const TextStyle(fontSize: 14, color: _kInk),
      validator:
          validator ??
          (required
              ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
              : null),
      decoration: InputDecoration(
        labelText: required ? '$label *' : label,
        labelStyle: const TextStyle(fontSize: 13, color: _kSubtext),
        prefixIcon:
            icon == null ? null : Icon(icon, size: 18, color: _kSubtext),
        counterText: '',
        filled: true,
        fillColor: _kBg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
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
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kRadius),
          borderSide: const BorderSide(color: _kDanger, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kRadius),
          borderSide: const BorderSide(color: _kDanger, width: 1.5),
        ),
      ),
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
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      value: options.contains(value) ? value : options.first,
      items:
          options
              .map(
                (o) => DropdownMenuItem(
                  value: o,
                  child: Text(labels[o] ?? o, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
      onChanged: (v) => onChanged(v ?? options.first),
      style: const TextStyle(fontSize: 14, color: _kInk),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 13, color: _kSubtext),
        prefixIcon:
            icon == null ? null : Icon(icon, size: 18, color: _kSubtext),
        filled: true,
        fillColor: _kBg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kRadius),
          borderSide: const BorderSide(color: _kBorder),
        ),
      ),
    ),
  );

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> options,
    required ValueChanged<String> onChanged,
    IconData? icon,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      value: options.contains(value) ? value : options.first,
      items:
          options
              .map(
                (o) => DropdownMenuItem(
                  value: o,
                  child: Text(o, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
      onChanged: (v) => onChanged(v ?? options.first),
      style: const TextStyle(fontSize: 14, color: _kInk),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 13, color: _kSubtext),
        prefixIcon:
            icon == null ? null : Icon(icon, size: 18, color: _kSubtext),
        filled: true,
        fillColor: _kBg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kRadius),
          borderSide: const BorderSide(color: _kBorder),
        ),
      ),
    ),
  );

  Widget _clusterDropdown() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      value:
          widget.clusters.any((c) => c.id == _selectedClusterId)
              ? _selectedClusterId
              : null,
      items:
          widget.clusters
              .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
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
      validator: (v) => (v == null || v.isEmpty) ? 'Select a cluster' : null,
      style: const TextStyle(fontSize: 14, color: _kInk),
      decoration: InputDecoration(
        labelText: 'Cluster *',
        labelStyle: const TextStyle(fontSize: 13, color: _kSubtext),
        prefixIcon: const Icon(Icons.hub_outlined, size: 18, color: _kSubtext),
        filled: true,
        fillColor: _kBg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kRadius),
          borderSide: const BorderSide(color: _kBorder),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kRadius),
          borderSide: const BorderSide(color: _kDanger, width: 1.2),
        ),
      ),
    ),
  );

  Widget _staffDropdown() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      value:
          widget.employees.any((e) => e.id == _selectedStaffId)
              ? _selectedStaffId
              : null,
      items:
          widget.employees
              .map((e) => DropdownMenuItem(value: e.id, child: Text(e.name)))
              .toList(),
      onChanged: (id) {
        final emp = widget.employees.firstWhere(
          (e) => e.id == id,
          orElse: () => _Employee(id: '', name: ''),
        );
        setState(() {
          _selectedStaffId = emp.id;
          _selectedStaffName = emp.name;
        });
      },
      style: const TextStyle(fontSize: 14, color: _kInk),
      decoration: InputDecoration(
        labelText: 'Added by staff',
        labelStyle: const TextStyle(fontSize: 13, color: _kSubtext),
        prefixIcon: const Icon(
          Icons.support_agent_rounded,
          size: 18,
          color: _kSubtext,
        ),
        filled: true,
        fillColor: _kBg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_kRadius),
          borderSide: const BorderSide(color: _kBorder),
        ),
      ),
    ),
  );

  Widget _rolesGrid(List<String> roleKeys) => GridView.count(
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
            onTap: () => setState(() => _roles[role] = !selected),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? _kPrimary.withOpacity(0.08) : _kBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? _kPrimary : _kBorder,
                  width: selected ? 1.4 : 1,
                ),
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
