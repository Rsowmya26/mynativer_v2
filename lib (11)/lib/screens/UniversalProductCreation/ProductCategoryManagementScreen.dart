// lib/screens/ProductCategory/ProductCategoryManagementScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT CATEGORY MANAGEMENT SCREEN
//
// Flutter port of ProductCategory.php — gives the same functionality:
//   • List all product categories in a grid (icon + id + name)
//   • Live search/filter by name or id
//   • Add new category
//   • Edit existing category name
//   • Upload / replace category icon image
//   • Tap icon to preview full-size + download/share
//
// APIs used (matches PHP WEB_API.php redir[request] values):
//   • get_product_category_list   → load all categories
//   • add_product_category        → create category   (vcon[category_name])
//   • update_product_category     → update category    (vcon[category_id], vcon[category_name])
//   • Category icon upload        → POST multipart to UploadCategory.php
//     (mirrors ../../api/Product/UploadCategory.php — field names: image, category_id)
//
// Icon image URL pattern (from PHP):
//   https://ni.nativer.in/hc/mobility/category/{category_id}.png
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';

// ─── Design Tokens (blue theme — matches live_orders_list_screen) ────────────
const Color _kBg = Color(0xFFF2F4FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kPrimary = Color(0xFF3B6FFF);
const Color _kPrimaryDeep = Color(0xFF6C4EFF);
const Color _kPrimarySoft = Color(0xFFEAEEFF);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODEL
// ─────────────────────────────────────────────────────────────────────────────

class ProductCategoryItem {
  final String id;
  final String name;
  final String active; // raw server value: 'true' | 'false' | '' | null-ish
  ProductCategoryItem({required this.id, required this.name, required this.active});

  /// Treats anything that isn't the literal string 'true' as inactive,
  /// including '', null, and unexpected values — matches the PHP endpoint's
  /// own loose handling (active_modules samples show '' and null in the wild).
  bool get isActive => active == 'true';

  factory ProductCategoryItem.fromJson(Map<String, dynamic> j) =>
      ProductCategoryItem(
        id: j['category_id']?.toString() ?? '',
        name: j['category_name']?.toString() ?? '',
        active: j['active']?.toString() ?? '',
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class ProductCategoryManagementScreen extends StatefulWidget {
  const ProductCategoryManagementScreen({super.key});

  @override
  State<ProductCategoryManagementScreen> createState() =>
      _ProductCategoryManagementScreenState();
}

class _ProductCategoryManagementScreenState
    extends State<ProductCategoryManagementScreen> {
  final _api = ApiService();
  final _searchController = TextEditingController();
  final _picker = ImagePicker();

  List<ProductCategoryItem> _allCategories = [];
  List<ProductCategoryItem> _filteredCategories = [];

  bool _loading = false;
  String? _loadError;
  String _searchTerm = '';

  // 'all' | 'active' | 'inactive' — sent to the server as status.
  String _statusFilter = 'all';

  // Enable/disable is allowed for super_admin OR admin, matching the
  // gating pattern used in UniversalProductCreationScreen (_isAdmin).
  bool _isAdmin = false;

  // Tracks which category is currently uploading an icon, for per-card spinner.
  String? _uploadingCategoryId;

  // Tracks which category is currently toggling active/inactive.
  String? _togglingCategoryId;

  // Summary counts for stat chips
  int _totalCount = 0;
  int _activeCount = 0;
  int _inactiveCount = 0;

  // Cache-busting suffix so a freshly-uploaded icon shows immediately.
  final Map<String, int> _iconCacheBust = {};

  @override
  void initState() {
    super.initState();
    _loadEmployeeProfile();
    _loadCategories();
  }

  Future<void> _loadEmployeeProfile() async {
    try {
      final profile = await _api.getEmployeeProfile();
      if (!mounted) return;
      setState(() {
        _isAdmin =
            (profile['is_super_admin'] == true) ||
                (profile['is_admin'] == true);
      });
    } catch (e) {
      // Non-fatal: enable/disable action simply stays hidden if this fails.
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: LOAD CATEGORIES
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _loadCategories() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final data = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: {'status': _statusFilter},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['product_category'] as List? ?? [];
        final categories =
        list
            .map(
              (e) =>
              ProductCategoryItem.fromJson(e as Map<String, dynamic>),
        )
            .toList();
        if (!mounted) return;
        setState(() {
          _allCategories = categories;
          _totalCount = categories.length;
          _activeCount = categories.where((c) => c.isActive).length;
          _inactiveCount = categories.where((c) => !c.isActive).length;
          _applySearch();
        });
      } else {
        if (!mounted) return;
        setState(() {
          _loadError =
              data['content']?['message']?.toString() ??
                  'Failed to load categories';
        });
        _showAlert(_loadError!, isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = 'Failed to load categories');
      _showAlert('Failed to load categories', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // STATUS FILTER
  // ─────────────────────────────────────────────────────────────────────────
  void _changeStatusFilter(String filter) {
    if (filter == _statusFilter) return;
    setState(() => _statusFilter = filter);
    _loadCategories();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SEARCH
  // ─────────────────────────────────────────────────────────────────────────
  void _onSearchChanged(String value) {
    setState(() {
      _searchTerm = value.trim();
      _applySearch();
    });
  }

  void _applySearch() {
    if (_searchTerm.isEmpty) {
      _filteredCategories = List.of(_allCategories);
      return;
    }
    final term = _searchTerm.toLowerCase();
    _filteredCategories =
        _allCategories
            .where(
              (c) =>
          c.name.toLowerCase().contains(term) ||
              c.id.toLowerCase().contains(term),
        )
            .toList();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ADD / EDIT MODAL
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _openCategoryModal({ProductCategoryItem? category}) async {
    final isEdit = category != null;
    final nameController = TextEditingController(text: category?.name ?? '');
    String? formError;
    bool submitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<void> submit() async {
              final name = nameController.text.trim();

              if (name.isEmpty) {
                setSheetState(
                      () => formError = 'Please enter a category name',
                );
                return;
              }
              if (!RegExp(r'^[a-zA-Z0-9\s]+$').hasMatch(name)) {
                setSheetState(
                      () =>
                  formError =
                  'Category name can only contain letters, numbers, and spaces',
                );
                return;
              }
              if (RegExp(r'^\d+$').hasMatch(name)) {
                setSheetState(
                      () =>
                  formError = 'Category name cannot contain only numbers',
                );
                return;
              }

              setSheetState(() {
                submitting = true;
                formError = null;
              });

              try {
                final requestTag =
                isEdit ? 'update_product_category' : 'add_product_category';
                final vcon = <String, dynamic>{'category_name': name};
                if (isEdit) {
                  vcon['category_id'] = category!.id;
                }

                final data = await _api.callApi(
                  requestTag: requestTag,
                  vcon: vcon,
                );

                if (data['content'] != null &&
                    data['content']['error'] != true) {
                  if (mounted) Navigator.pop(sheetContext);
                  _showAlert(
                    isEdit
                        ? 'Category updated successfully!'
                        : 'Category added successfully!',
                  );
                  _loadCategories();
                } else {
                  setSheetState(() {
                    formError =
                        data['content']?['message']?.toString() ??
                            'Failed to ${isEdit ? 'update' : 'add'} category';
                    submitting = false;
                  });
                }
              } catch (e) {
                setSheetState(() {
                  formError = 'An error occurred. Please try again.';
                  submitting = false;
                });
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Container(
                decoration: const BoxDecoration(
                  color: _kWhite,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: _kBorder,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Text(
                      isEdit ? 'Edit Category' : 'Add Category',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameController,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'Category Name *',
                        filled: true,
                        fillColor: _kBg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    if (formError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _kDanger.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: _kDanger,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                formError!,
                                style: const TextStyle(
                                  color: _kDanger,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed:
                            submitting
                                ? null
                                : () => Navigator.pop(sheetContext),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(color: _kBorder),
                              ),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: submitting ? null : submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _kPrimary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 0,
                            ),
                            child:
                            submitting
                                ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                                : Text(isEdit ? 'Update' : 'Save'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    nameController.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ICON UPLOAD
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _handleIconUpload(ProductCategoryItem category) async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked == null) return;

      setState(() => _uploadingCategoryId = category.id);

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://ni.nativer.in/hc/crista/api/Product/UploadCategory.php'),
      );
      final bytes = await picked.readAsBytes();
      final filename = picked.name;

      request.fields['category_id'] = category.id;
      request.files.add(http.MultipartFile.fromBytes(
        'image',
        bytes,
        filename: filename,
      ));

      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode != 200) {
        throw Exception('Server error ${response.statusCode}');
      }

      // Try to parse JSON error flag; if body isn't JSON treat as success.
      try {
        final body = response.body.trim();
        if (body.startsWith('{')) {
          final decoded = Map<String, dynamic>.from(
            // ignore: avoid_dynamic_calls
            (jsonDecode(body) as Map),
          );
          if (decoded['error'] == true) {
            throw Exception(decoded['message']?.toString() ?? 'Upload failed');
          }
        }
      } catch (parseError) {
        // If it's our own Exception re-throw it; otherwise ignore parse error.
        if (parseError is Exception &&
            parseError.toString().contains('Upload failed')) {
          rethrow;
        }
      }

      if (!mounted) return;
      setState(() {
        _iconCacheBust[category.id] = DateTime.now().millisecondsSinceEpoch;
      });
      _showAlert('Icon uploaded successfully!');
    } catch (e) {
      _showAlert('Failed to upload icon: ${e.toString().replaceFirst('Exception: ', '')}', isError: true);
    } finally {
      if (mounted) setState(() => _uploadingCategoryId = null);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ENABLE / DISABLE (super_admin / admin only)
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _handleToggleStatus(ProductCategoryItem category) async {
    final enabling = !category.isActive;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Text(enabling ? 'Enable Category' : 'Disable Category'),
        content: Text(
          enabling
              ? 'Enable "${category.name}"? It will become visible/usable again.'
              : 'Disable "${category.name}"? It will be hidden from active use.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: enabling ? _kSuccess : _kDanger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(enabling ? 'Enable' : 'Disable'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _togglingCategoryId = category.id);

    try {
      final data = await _api.updateProductCategoryStatus(
        categoryId: category.id,
        enable: enabling,
      );

      final content = data['content'];
      if (content != null && content['error'] != true) {
        _showAlert(
          content['message']?.toString() ??
              (enabling
                  ? 'Category enabled successfully!'
                  : 'Category disabled successfully!'),
        );
        _loadCategories();
      } else {
        _showAlert(
          content?['message']?.toString() ?? 'Failed to update status',
          isError: true,
        );
      }
    } catch (e) {
      _showAlert('Failed to update status. Please try again.', isError: true);
    } finally {
      if (mounted) setState(() => _togglingCategoryId = null);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ICON PREVIEW
  // ─────────────────────────────────────────────────────────────────────────
  void _previewIcon(ProductCategoryItem category) {
    showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: _kWhite,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${category.name.isEmpty ? 'Category' : category.name} (ID: ${category.id})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _CategoryImage(
                    categoryId: category.id,
                    cacheBust: _iconCacheBust[category.id],
                    fit: BoxFit.contain,
                    height: 240,
                    placeholderIcon: Icons.image_not_supported_outlined,
                    placeholderSize: 48,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────
  void _showAlert(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _kDanger : _kSuccess,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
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
        children: [
          _buildSearchBar(),
          Expanded(child: _buildBody()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openCategoryModal(),
        backgroundColor: _kPrimary,
        foregroundColor: Colors.white,
        elevation: 4,
        child: const Icon(Icons.add_rounded),
      ),
    );
  }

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
      'Product Categories',
      style: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: _kInk,
        letterSpacing: -0.3,
      ),
    ),
    actions: [
      IconButton(
        icon: Icon(
          Icons.refresh_rounded,
          color: _loading ? _kSubtext : _kPrimary,
        ),
        onPressed: _loading ? null : _loadCategories,
        tooltip: 'Refresh',
      ),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  Widget _buildSearchBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Search field
        SizedBox(
          height: 42,
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            style: const TextStyle(fontSize: 14, color: _kInk),
            decoration: InputDecoration(
              hintText: 'Search categories...',
              hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _kSubtext),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                icon: const Icon(Icons.close_rounded, size: 18, color: _kSubtext),
                onPressed: () {
                  _searchController.clear();
                  _onSearchChanged('');
                },
              )
                  : null,
              filled: true,
              fillColor: _kBg,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Stat chips row — matches Universal Product style
        Row(
          children: [
            _buildStatChip(
              label: 'Total',
              count: _totalCount,
              color: _kPrimary,
              filterKey: 'all',
            ),
            _buildDivider(),
            _buildStatChip(
              label: 'Active',
              count: _activeCount,
              color: _kSuccess,
              filterKey: 'active',
            ),
            _buildDivider(),
            _buildStatChip(
              label: 'Inactive',
              count: _inactiveCount,
              color: _kSubtext,
              filterKey: 'inactive',
            ),
          ],
        ),

        const SizedBox(height: 10),
      ],
    ),
  );

  Widget _buildDivider() => Container(
    width: 1,
    height: 32,
    color: _kBorder,
    margin: const EdgeInsets.symmetric(horizontal: 4),
  );

  Widget _buildStatChip({
    required String label,
    required int count,
    required Color color,
    required String filterKey,
  }) {
    final selected = _statusFilter == filterKey;
    return Expanded(
      child: GestureDetector(
        onTap: () => _changeStatusFilter(filterKey),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: selected ? color.withOpacity(0.08) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              Text(
                count.toString(),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: selected ? color : color,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? color : _kSubtext,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // STATUS FILTER
  // ─────────────────────────────────────────────────────────────────────────
  static const Map<String, String> _statusFilterLabels = {
    'all': 'All',
    'active': 'Active',
    'inactive': 'Inactive',
  };

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: _kPrimary),
      );
    }

    if (_loadError != null && _allCategories.isEmpty) {
      return _buildEmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Something went wrong',
        subtitle: _loadError!,
      );
    }

    if (_filteredCategories.isEmpty) {
      final filterLabel = switch (_statusFilter) {
        'active' => 'active ',
        'inactive' => 'inactive ',
        _ => '',
      };
      return _buildEmptyState(
        icon: Icons.folder_open_rounded,
        title: 'No Categories Found',
        subtitle:
        _searchTerm.isNotEmpty
            ? 'No ${filterLabel}categories found for "$_searchTerm"'
            : _statusFilter == 'all'
            ? 'Tap the + button to create your first category'
            : 'No ${filterLabel}categories yet',
      );
    }

    return RefreshIndicator(
      color: _kPrimary,
      onRefresh: _loadCategories,
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: _filteredCategories.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          return _buildCategoryCard(_filteredCategories[index]);
        },
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: _kSubtext.withOpacity(0.6)),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _kSubtext),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () => _openCategoryModal(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Category'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kPrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryCard(ProductCategoryItem category) {
    final isUploading = _uploadingCategoryId == category.id;
    final isToggling = _togglingCategoryId == category.id;

    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Image
            GestureDetector(
              onTap: () => _previewIcon(category),
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: _kBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: isUploading
                    ? const Center(
                  child: CircularProgressIndicator(color: _kPrimary, strokeWidth: 2),
                )
                    : _CategoryImage(
                  categoryId: category.id,
                  cacheBust: _iconCacheBust[category.id],
                  fit: BoxFit.cover,
                  placeholderIcon: Icons.image_outlined,
                  placeholderSize: 28,
                ),
              ),
            ),
            const SizedBox(width: 12),

            // ID + Name + action buttons
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ID badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _kPrimarySoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      category.id,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: _kPrimary,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Name
                  Text(
                    category.name.isEmpty ? 'Unnamed Category' : category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Action buttons row
                  Row(
                    children: [
                      _iconActionButton(
                        icon: Icons.edit_rounded,
                        color: _kPrimary,
                        tooltip: 'Edit',
                        onTap: () => _openCategoryModal(category: category),
                      ),
                      const SizedBox(width: 8),
                      _iconActionButton(
                        icon: Icons.upload_rounded,
                        color: _kSuccess,
                        tooltip: 'Upload Image',
                        onTap: isUploading ? null : () => _handleIconUpload(category),
                      ),
                      if (_isAdmin) ...[
                        const SizedBox(width: 8),
                        isToggling
                            ? const SizedBox(
                          width: 36,
                          height: 36,
                          child: Padding(
                            padding: EdgeInsets.all(7),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _kDanger,
                            ),
                          ),
                        )
                            : _iconActionButton(
                          icon: category.isActive
                              ? Icons.toggle_on_rounded
                              : Icons.toggle_off_rounded,
                          color: category.isActive ? _kSuccess : _kSubtext,
                          tooltip: category.isActive ? 'Disable' : 'Enable',
                          onTap: () => _handleToggleStatus(category),
                        ),
                      ],
                      const Spacer(),
                      // Active status dot
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: category.isActive
                              ? _kSuccess.withOpacity(0.1)
                              : _kSubtext.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: category.isActive ? _kSuccess : _kSubtext,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              category.isActive ? 'Active' : 'Inactive',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: category.isActive ? _kSuccess : _kSubtext,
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
          ],
        ),
      ),
    );
  }

  Widget _iconActionButton({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            border: Border.all(color: color.withOpacity(0.25)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CATEGORY IMAGE WIDGET (proxy URL → graceful fallback on error)
// Mirrors PackingScreen's _PackingImage: loads through the server-side proxy
// (avoids CORS / hotlink issues), shows a spinner while loading, and falls
// back to a placeholder icon instead of a broken-image glyph on failure.
// ─────────────────────────────────────────────────────────────────────────────

class _CategoryImage extends StatefulWidget {
  final String categoryId;
  final int? cacheBust;
  final BoxFit fit;
  final double? width;
  final double? height;
  final IconData placeholderIcon;
  final double placeholderSize;

  const _CategoryImage({
    required this.categoryId,
    required this.fit,
    this.cacheBust,
    this.width,
    this.height,
    this.placeholderIcon = Icons.image_outlined,
    this.placeholderSize = 30,
  });

  @override
  State<_CategoryImage> createState() => _CategoryImageState();
}

class _CategoryImageState extends State<_CategoryImage> {
  bool _failed = false;
  late String _url;

  @override
  void initState() {
    super.initState();
    _buildUrl();
  }

  @override
  void didUpdateWidget(_CategoryImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Re-fetch if the category changed or a new icon was just uploaded
    // (cacheBust changes after a successful upload).
    if (oldWidget.categoryId != widget.categoryId ||
        oldWidget.cacheBust != widget.cacheBust) {
      _failed = false;
      _buildUrl();
    }
  }

  void _buildUrl() {
    // Cache-bust on explicit upload (widget.cacheBust), otherwise bucket by
    // minute like _PackingImage so repeated builds reuse Flutter's ImageCache
    // instead of re-downloading on every rebuild.
    final bust =
        widget.cacheBust ?? (DateTime.now().millisecondsSinceEpoch ~/ 60000);
    _url =
    '${ApiService.categoryImageProxyUrl(widget.categoryId)}&v=$bust';
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _placeholder();

    return Image.network(
      _url,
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
    child: Center(
      child: Icon(
        widget.placeholderIcon,
        size: widget.placeholderSize,
        color: _kSubtext,
      ),
    ),
  );
}