// lib/screens/expenses/ExpenseCategoryScreen.dart
//
// Flutter port of ExpenseCategory.php
// UI restyled to match ProductCategoryManagementScreen (blue theme):
//   • White app bar with back arrow, bold title, refresh action
//   • Search field + stat chips (Total / Credit / Debit)
//   • Card list with soft-coloured icon tile, badges, circular action buttons
//   • FAB → bottom sheet for Add / tap card → same sheet for Edit
//   • Floating snackbars for success / error
//   • Server-side search + pagination + per-page selector (unchanged logic)
//
// APIs (unchanged):
//   get_expense_category, add_expense_category,
//   update_expense_category, delete_expense_category

import 'dart:async';

import 'package:flutter/material.dart';

// Adjust these imports to match your project structure
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

// ─── Design Tokens (blue theme — same as ProductCategoryManagementScreen) ────
const Color _kBg = Color(0xFFF2F4FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kPrimary = Color(0xFF3B6FFF);
const Color _kPrimarySoft = Color(0xFFEAEEFF);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);

const List<String> _kSuggestionTypes = [
  'Employee',
  'Supplier',
  'Customer',
  'None',
];

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
class ExpenseCategory {
  final String categoryId;
  final String categoryName;
  final String creditDebit;
  final String suggestionType;
  final String distributionCenter;

  const ExpenseCategory({
    required this.categoryId,
    required this.categoryName,
    required this.creditDebit,
    required this.suggestionType,
    required this.distributionCenter,
  });

  bool get isCredit => creditDebit.toLowerCase() == 'credit';
  bool get isDebit => creditDebit.toLowerCase() == 'debit';

  factory ExpenseCategory.fromJson(Map<String, dynamic> j) {
    return ExpenseCategory(
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? 'N/A',
      creditDebit: j['credit_debit']?.toString() ?? 'N/A',
      suggestionType: j['suggestion_type']?.toString() ?? 'None',
      distributionCenter: j['distribution_center']?.toString() ?? 'DC1',
    );
  }
}

class PaginationData {
  final int currentPage;
  final int lastPage;
  final int perPage;
  final int total;

  const PaginationData({
    required this.currentPage,
    required this.lastPage,
    required this.perPage,
    required this.total,
  });

  factory PaginationData.fromJson(Map<String, dynamic> j) {
    // API returns: page, per_page, total_records, total_pages
    // (older keys current_page / last_page / total are also accepted)
    int read(List<String> keys, int fallback) {
      for (final k in keys) {
        final v = int.tryParse(j[k]?.toString() ?? '');
        if (v != null) return v;
      }
      return fallback;
    }

    return PaginationData(
      currentPage: read(['page', 'current_page'], 1),
      lastPage: read(['total_pages', 'last_page'], 1),
      perPage: read(['per_page'], 10),
      total: read(['total_records', 'total'], 0),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class ExpenseCategoryScreen extends StatefulWidget {
  const ExpenseCategoryScreen({super.key});

  @override
  State<ExpenseCategoryScreen> createState() => _ExpenseCategoryScreenState();
}

class _ExpenseCategoryScreenState extends State<ExpenseCategoryScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Accounts';

  @override
  String getAnalyticsPageName() => 'ExpenseCategory';

  final _api = ApiService();

  // Session
  String _employeeId = '';

  // Data state
  List<ExpenseCategory> _categories = [];
  PaginationData _pagination = const PaginationData(
    currentPage: 1,
    lastPage: 1,
    perPage: 10,
    total: 0,
  );
  bool _loading = true;
  String? _error;

  // Filters & pagination
  int _currentPage = 1;
  static const int _perPage = 50; // fixed, same as Stock Entry
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  // Which card is currently being deleted (per-card spinner)
  String? _deletingId;

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadSession() async {
    final ctx = await _api.getAuthContext();
    if (!mounted) return;
    setState(() {
      _employeeId = ctx['employee_id'] ?? '';
    });
    _loadCategories(page: 1);
  }

  // ───────────────────────────────────────────────────────────────────────────
  // API CALLS
  // ───────────────────────────────────────────────────────────────────────────

  Future<void> _loadCategories({int page = 1}) async {
    setState(() {
      _loading = true;
      _error = null;
      _currentPage = page;
    });

    try {
      final vcon = <String, dynamic>{'page': page, 'per_page': _perPage};
      final search = _searchCtrl.text.trim();
      if (search.isNotEmpty) {
        vcon['category_name'] = search;
      }

      final data = await _api.callApi(
        requestTag: 'get_expense_category',
        vcon: vcon,
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to load');
      }

      final rawList =
          (content['data'] as List? ?? []).whereType<Map<String, dynamic>>();
      final pag = content['pagination'] as Map<String, dynamic>? ?? {};

      if (!mounted) return;
      setState(() {
        _categories = rawList.map(ExpenseCategory.fromJson).toList();
        _pagination = PaginationData.fromJson(pag);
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

  /// Adds (existing == null) or updates a category.
  /// Returns null on success, or an error message on failure.
  Future<String?> _saveCategory({
    ExpenseCategory? existing,
    required String name,
    required String type,
    required String suggestion,
  }) async {
    try {
      dynamic data;

      if (existing == null) {
        data = await _api.callApi(
          requestTag: 'add_expense_category',
          vcon: {
            'category_name': name,
            'distribution_center': 'DC1', // Hardcoded in PHP
            'credit_debit': type,
            'suggestion_type': suggestion,
            'created_staff': _employeeId,
            'app': 'base_access',
            'is_web_console': true,
          },
          requireAuth: true,
        );
      } else {
        data = await _api.callApi(
          requestTag: 'update_expense_category',
          vcon: {
            'category_id': _formatId(existing.categoryId),
            'category_name': name,
            'distribution_center': 'DC1',
            'credit_debit': type,
            'suggestion_type': suggestion,
            'employee_id': _employeeId,
            'app': 'base_access',
            'is_web_console': true,
          },
          requireAuth: true,
        );
      }

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        return content['message']?.toString() ??
            'Failed to ${existing == null ? 'add' : 'update'} category';
      }
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<void> _deleteCategory(ExpenseCategory cat) async {
    setState(() => _deletingId = cat.categoryId);
    try {
      final data = await _api.callApi(
        requestTag: 'delete_expense_category',
        vcon: {
          'category_id': _formatId(cat.categoryId),
          'employee_id': _employeeId,
          'app': 'base_access',
          'is_web_console': true,
        },
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to delete');
      }

      _showAlert('Expense category deleted successfully!');

      // If we just removed the last item on a later page, step back one page.
      final goBack = _categories.length == 1 && _currentPage > 1;
      await _loadCategories(page: goBack ? _currentPage - 1 : _currentPage);
    } catch (e) {
      _showAlert(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _deletingId = null);
    }
  }

  /// Ensure format ECID_XXXXX
  String _formatId(String id) {
    if (id.startsWith('ECID_')) return id;
    return 'ECID_${id.padLeft(5, '0')}';
  }

  // ───────────────────────────────────────────────────────────────────────────
  // SEARCH / FILTER / PAGING
  // ───────────────────────────────────────────────────────────────────────────

  void _onSearchChanged(String _) {
    setState(() {}); // refresh clear (×) button
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      _loadCategories(page: 1);
    });
  }

  // ───────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ───────────────────────────────────────────────────────────────────────────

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

  // ───────────────────────────────────────────────────────────────────────────
  // ADD / EDIT BOTTOM SHEET
  // ───────────────────────────────────────────────────────────────────────────

  Future<void> _openCategoryModal({ExpenseCategory? category}) async {
    final isEdit = category != null;
    final nameController = TextEditingController(
      text: category?.categoryName ?? '',
    );
    final ExpenseCategory? target = category;
    String type = 'credit';
    if (target != null) {
      type = target.creditDebit.toLowerCase() == 'credit' ? 'credit' : 'debit';
    }
    String suggestion = 'None';
    if (target != null && _kSuggestionTypes.contains(target.suggestionType)) {
      suggestion = target.suggestionType;
    }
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
                setSheetState(() => formError = 'Please enter a category name');
                return;
              }

              setSheetState(() {
                submitting = true;
                formError = null;
              });

              final err = await _saveCategory(
                existing: category,
                name: name,
                type: type,
                suggestion: suggestion,
              );

              if (err == null) {
                if (sheetContext.mounted) Navigator.pop(sheetContext);
                _showAlert(
                  isEdit
                      ? 'Expense category updated successfully!'
                      : 'Expense category added successfully!',
                );
                _loadCategories(page: isEdit ? _currentPage : 1);
              } else {
                setSheetState(() {
                  formError = err;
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
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: SingleChildScrollView(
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
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isEdit
                                  ? 'Edit Expense Category'
                                  : 'Add Expense Category',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: _kInk,
                              ),
                            ),
                          ),
                          if (isEdit)
                            Tooltip(
                              message: 'Delete',
                              child: InkWell(
                                onTap:
                                    submitting
                                        ? null
                                        : () async {
                                          if (target == null) return;
                                          final ok = await _askDeleteConfirm(
                                            target,
                                          );
                                          if (ok && sheetContext.mounted) {
                                            Navigator.pop(sheetContext);
                                            _deleteCategory(target);
                                          }
                                        },
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: _kDanger.withOpacity(0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 20,
                                    color: _kDanger,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Name
                      const Text(
                        'Category Name',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _kSubtext,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: nameController,
                        autofocus: true,
                        textCapitalization: TextCapitalization.words,
                        decoration: _fieldDecoration('Enter category name'),
                      ),
                      const SizedBox(height: 14),

                      // Type (Credit / Debit)
                      const Text(
                        'Type',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _kSubtext,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _typeChoice(
                              label: 'Credit',
                              icon: Icons.arrow_downward_rounded,
                              color: _kSuccess,
                              selected: type == 'credit',
                              onTap: () => setSheetState(() => type = 'credit'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _typeChoice(
                              label: 'Debit',
                              icon: Icons.arrow_upward_rounded,
                              color: _kDanger,
                              selected: type == 'debit',
                              onTap: () => setSheetState(() => type = 'debit'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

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
              ),
            );
          },
        );
      },
    );

    nameController.dispose();
  }

  InputDecoration _fieldDecoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
    filled: true,
    fillColor: _kBg,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  );

  Widget _typeChoice({
    required String label,
    required IconData icon,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.10) : _kBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? color : Colors.transparent),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: selected ? color : _kSubtext),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? color : _kSubtext,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // DELETE CONFIRM
  // ───────────────────────────────────────────────────────────────────────────

  Future<bool> _askDeleteConfirm(ExpenseCategory cat) async {
    final typeColor =
        cat.isCredit ? _kSuccess : (cat.isDebit ? _kDanger : _kSubtext);

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => Dialog(
            backgroundColor: _kWhite,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Warning icon
                  Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: _kDanger.withOpacity(0.10),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: _kDanger,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.delete_forever_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Delete Category?',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _kInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'You are about to permanently delete this expense category.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: _kSubtext),
                  ),
                  const SizedBox(height: 16),

                  // Category summary
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _kBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _kBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cat.categoryName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _kInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _badge(
                          text: cat.creditDebit.toUpperCase(),
                          bg: typeColor.withOpacity(0.12),
                          fg: typeColor,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Warning note
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _kDanger.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: _kDanger,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'This action cannot be undone.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: _kDanger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _kInk,
                            side: const BorderSide(color: _kBorder),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => Navigator.pop(ctx, true),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                          ),
                          label: const Text(
                            'Delete',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kDanger,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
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

    return confirmed == true;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // BUILD
  // ───────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [_buildSearchBar(), Expanded(child: _buildBody())],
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
      'Expense Categories',
      style: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: _kInk,
        letterSpacing: -0.3,
      ),
    ),
    actions: [
      if (_pagination.lastPage > 1) ...[
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_left_rounded,
            size: 30,
            color: _pagination.currentPage > 1 ? _kPrimary : _kSubtext,
          ),
          onPressed:
              _pagination.currentPage > 1 && !_loading
                  ? () => _loadCategories(page: _pagination.currentPage - 1)
                  : null,
        ),
        Text(
          '${_pagination.currentPage}/${_pagination.lastPage}',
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
            color:
                _pagination.currentPage < _pagination.lastPage
                    ? _kPrimary
                    : _kSubtext,
          ),
          onPressed:
              _pagination.currentPage < _pagination.lastPage && !_loading
                  ? () => _loadCategories(page: _pagination.currentPage + 1)
                  : null,
        ),
        const SizedBox(width: 4),
      ],
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  Widget _buildSearchBar() {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: SizedBox(
        height: 42,
        child: TextField(
          controller: _searchCtrl,
          onChanged: _onSearchChanged,
          style: const TextStyle(fontSize: 14, color: _kInk),
          decoration: InputDecoration(
            hintText: 'Search expense categories...',
            hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
            prefixIcon: const Icon(
              Icons.search_rounded,
              size: 18,
              color: _kSubtext,
            ),
            suffixIcon:
                _searchCtrl.text.isNotEmpty
                    ? IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: _kSubtext,
                      ),
                      onPressed: () {
                        _searchCtrl.clear();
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
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }

    if (_error != null) {
      return _buildEmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Something went wrong',
        subtitle: _error!,
        showAdd: false,
      );
    }

    final items = _categories;

    if (items.isEmpty) {
      final searching = _searchCtrl.text.trim().isNotEmpty;
      return _buildEmptyState(
        icon: Icons.receipt_long_rounded,
        title: 'No Categories Found',
        subtitle:
            searching
                ? 'No expense categories found for "${_searchCtrl.text.trim()}"'
                : 'Tap the + button to create your first expense category',
        showAdd: true,
      );
    }

    return RefreshIndicator(
      color: _kPrimary,
      onRefresh: () => _loadCategories(page: _currentPage),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final number =
              ((_pagination.currentPage - 1) * _pagination.perPage) +
              _categories.indexOf(items[i]) +
              1;
          return _buildCategoryCard(items[i], number);
        },
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool showAdd,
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
            if (showAdd)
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
              )
            else
              OutlinedButton.icon(
                onPressed: () => _loadCategories(page: _currentPage),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _kPrimary,
                  side: const BorderSide(color: _kPrimary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryCard(ExpenseCategory cat, int number) {
    final isDeleting = _deletingId == cat.categoryId;
    final typeColor =
        cat.isCredit ? _kSuccess : (cat.isDebit ? _kDanger : _kSubtext);

    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isDeleting ? null : () => _openCategoryModal(category: cat),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // ── Blue number avatar ──────────────────────────────────
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: _kPrimary,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$number',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                // ── Name ────────────────────────────────────────────────
                Expanded(
                  child: Text(
                    cat.categoryName.isEmpty
                        ? 'Unnamed Category'
                        : cat.categoryName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // ── Credit / Debit badge (or spinner while deleting) ────
                isDeleting
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _kDanger,
                      ),
                    )
                    : _badge(
                      text: cat.creditDebit.toUpperCase(),
                      bg: typeColor.withOpacity(0.12),
                      fg: typeColor,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge({required String text, required Color bg, required Color fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: fg,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
