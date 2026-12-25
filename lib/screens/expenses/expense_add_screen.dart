// lib/screens/expense/expense_add_screen.dart
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import 'expense_bill_tab.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────
const Color _kBg = Color(0xFFF5F7FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB);
const Color _kSuccess = Color(0xFF16A34A);
const Color _kDanger = Color(0xFFDC2626);
const Color _kAccentBg = Color(0xFFEFF6FF);
const Color _kSuccessBg = Color(0xFFECFDF3);
const Color _kDangerBg = Color(0xFFFEF3F2);
const Color _kLabel = Color(0xFF475467);

class ExpenseAddScreen extends StatefulWidget {
  /// Next voucher number (from list API balance_summary.next_voucher_number).
  final String? voucherNumber;

  const ExpenseAddScreen({super.key, this.voucherNumber});

  @override
  State<ExpenseAddScreen> createState() => _ExpenseAddScreenState();
}

class _ExpenseAddScreenState extends State<ExpenseAddScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  XFile? _billFile;
  final _api = ApiService();
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;

  // Dropdown Data
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _subCategories = [];
  List<Map<String, dynamic>> _dcs = [];
  bool _loadingData = true;

  // Selected Values
  Map<String, dynamic>? _selectedCategory;
  Map<String, dynamic>? _selectedSubCategory;
  Map<String, dynamic>? _selectedGivenBy;
  Map<String, dynamic>? _selectedGotBy;
  Map<String, dynamic>? _selectedVerifiedBy;
  Map<String, dynamic>? _selectedApprovedBy;
  String _selectedDcId = '';
  String _selectedModeOfPayment = 'cash';

  String _creditDebit = '';
  bool _isCollectionCategory = false;

  // Controllers
  final _voucherCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _tax1Ctrl = TextEditingController(text: '0');
  final _tax2Ctrl = TextEditingController(text: '0');
  final _tax3Ctrl = TextEditingController(text: '0');
  final _gstCtrl = TextEditingController(text: '0');
  final _gstNumberCtrl = TextEditingController();
  final _gstDescCtrl = TextEditingController();

  DateTime _date = DateTime.now();
  DateTime _expenseFromDate = DateTime.now();
  DateTime _expenseToDate = DateTime.now();
  DateTime _gstBillDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _voucherCtrl.text = widget.voucherNumber ?? '';
    _tabCtrl = TabController(length: 2, vsync: this)..addListener(() {
      if (mounted) setState(() {});
    });
    _loadDropdowns();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _voucherCtrl.dispose();
    _amountCtrl.dispose();
    _descCtrl.dispose();
    _tax1Ctrl.dispose();
    _tax2Ctrl.dispose();
    _tax3Ctrl.dispose();
    _gstCtrl.dispose();
    _gstNumberCtrl.dispose();
    _gstDescCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDropdowns() async {
    try {
      final results = await Future.wait([
        _api.callApi(
          requestTag: 'get_expense_category',
          vcon: {'app': 'expense'},
          requireAuth: true,
        ),
        _api.callApi(
          requestTag: 'get_employees',
          vcon: {'app': 'base_access', 'is_web_console': 'true'},
          requireAuth: true,
        ),
        _api.callApi(
          requestTag: 'get_dcm',
          vcon: {'app': 'expense'},
          requireAuth: true,
        ),
      ]);

      final catData = results[0]['content']?['data'] as List? ?? [];
      final empData = results[1]['content']?['data'] as List? ?? [];
      final dcData = results[2]['content']?['data'] as List? ?? [];

      if (!mounted) return;
      setState(() {
        _categories = catData.map((e) => Map<String, dynamic>.from(e)).toList();
        _employees = empData.map((e) => Map<String, dynamic>.from(e)).toList();
        _dcs = dcData.map((e) => Map<String, dynamic>.from(e)).toList();
        _loadingData = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loadingData = false);
    }
  }

  Future<void> _loadSubCategoryData(String type) async {
    setState(() => _subCategories = []);
    try {
      Map<String, dynamic> response;
      if (type == 'Supplier') {
        response = await _api.callApi(
          requestTag: 'get_suppliers_list',
          vcon: {},
          requireAuth: true,
        );
        final list = response['content']?['supplier'] as List? ?? [];
        setState(
          () =>
              _subCategories =
                  list
                      .map(
                        (e) => {
                          'id': e['user_id']?.toString() ?? '',
                          'name':
                              '${e['first_name'] ?? ''} ${e['last_name'] ?? ''}'
                                  .trim(),
                        },
                      )
                      .toList(),
        );
      } else if (type == 'Employee') {
        setState(
          () =>
              _subCategories =
                  _employees
                      .map(
                        (e) => {
                          'id': e['employee_id']?.toString() ?? '',
                          'name':
                              e['employee_name'] ??
                              '${e['first_name'] ?? ''} ${e['last_name'] ?? ''}'
                                  .trim(),
                        },
                      )
                      .toList(),
        );
      } else if (type == 'Customer') {
        response = await _api.callApi(
          requestTag: 'user_dropdown_list',
          vcon: {},
          requireAuth: true,
        );
        final list = response['content']?['users'] as List? ?? [];
        setState(
          () =>
              _subCategories =
                  list
                      .map(
                        (e) => {
                          'id': e['user_id']?.toString() ?? '',
                          'name':
                              '${e['first_name'] ?? ''} ${e['last_name'] ?? ''}'
                                  .trim(),
                        },
                      )
                      .toList(),
        );
      }
    } catch (e) {
      debugPrint('Error loading subcategories: $e');
    }
  }

  void _onCategoryChanged(Map<String, dynamic>? cat) {
    setState(() {
      _selectedCategory = cat;
      _selectedSubCategory = null;
      _subCategories = [];
      _selectedGotBy = null; // Reset Received By exactly like PHP

      _creditDebit = cat?['credit_debit']?.toString().toLowerCase() ?? '';

      final categoryName =
          (cat?['category_name'] ?? '').toString().toLowerCase();
      _isCollectionCategory =
          categoryName.contains('collection') ||
          categoryName.contains('unresolved amount');

      final sug = cat?['suggestion_type']?.toString() ?? 'None';
      if (sug != 'None') {
        _loadSubCategoryData(sug);
      }
    });
  }

  void _onSubCategoryChanged(Map<String, dynamic>? subCat) {
    setState(() {
      _selectedSubCategory = subCat;

      // PHP Logic: Auto-fill Received By with Subcategory
      if (subCat != null) {
        _selectedGotBy = {
          'employee_id': subCat['id'],
          'employee_name': subCat['name'],
        };
      } else {
        _selectedGotBy = null;
      }
    });
  }

  String _fmtIso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtDisplay(DateTime d) {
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
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}';
  }

  Future<void> _pickDate({required String type}) async {
    final initial =
        type == 'date'
            ? _date
            : type == 'from'
            ? _expenseFromDate
            : type == 'to'
            ? _expenseToDate
            : _gstBillDate;
    final p = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (p != null) {
      setState(() {
        if (type == 'date') {
          _date = p;
          _expenseFromDate =
              p; // PHP logic: update from/to when main date changes
          _expenseToDate = p;
        } else if (type == 'from') {
          _expenseFromDate = p;
        } else if (type == 'to') {
          _expenseToDate = p;
        } else if (type == 'gst') {
          _gstBillDate = p;
        }
      });
    }
  }

  void _showAlert(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _kDanger : _kSuccess,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      _tabCtrl.animateTo(0);
      return;
    }

    if (_selectedCategory == null) {
      _showAlert('Please select a category', isError: true);
      return;
    }

    // Amount Validation & Category Limit
    final amt = double.tryParse(_amountCtrl.text) ?? 0;
    final maxAmount = _isCollectionCategory ? 100000 : 40000;
    if (amt <= 0) {
      _showAlert('Enter valid amount', isError: true);
      return;
    }
    if (amt > maxAmount) {
      _showAlert(
        'Amount cannot exceed ₹$maxAmount for this category',
        isError: true,
      );
      return;
    }

    // Voucher Validation (Strict 1-5 digits)
    final voucher = _voucherCtrl.text.trim();
    if (voucher.isNotEmpty &&
        (voucher.length > 5 || int.tryParse(voucher) == null)) {
      _showAlert('Voucher number must be 1-5 digits only', isError: true);
      return;
    }

    setState(() => _saving = true);
    try {
      // Upload the bill photo (if any) first, so the saved name goes with the expense.
      String billName = '';
      if (_billFile != null) {
        billName = await ExpenseBillUploader.processAndUpload(
          file: _billFile!,
          reference: 'new_expense',
        );
      }

      final data = await _api.callApi(
        requestTag: 'add_expense_entry',
        vcon: {
          'category_id': _selectedCategory!['category_id'],
          'sub_category_id': _selectedSubCategory?['id'] ?? '',
          'sub_category': _selectedSubCategory?['name'] ?? '',
          'voucher_num': voucher,
          'date': _fmtIso(_date),
          'credit': _creditDebit == 'credit' ? amt : 0,
          'debit': _creditDebit == 'debit' ? amt : 0,
          'expenses_from': _fmtIso(_expenseFromDate),
          'expenses_to': _fmtIso(_expenseToDate),
          'tax_1': double.tryParse(_tax1Ctrl.text) ?? 0,
          'tax_2': double.tryParse(_tax2Ctrl.text) ?? 0,
          'tax_3': double.tryParse(_tax3Ctrl.text) ?? 0,
          'mode_of_payment': _selectedModeOfPayment,
          'description': _descCtrl.text,
          'given_id': _selectedGivenBy?['employee_id'] ?? '',
          'got_id': _selectedGotBy?['employee_id'] ?? '',
          'verified_id': _selectedVerifiedBy?['employee_id'] ?? '',
          'approved_id': _selectedApprovedBy?['employee_id'] ?? '',
          'dc_id': _selectedDcId,
          'gst': double.tryParse(_gstCtrl.text) ?? 0,
          'gst_bill_date': _fmtIso(_gstBillDate),
          'gst_number': _gstNumberCtrl.text,
          'gst_description': _gstDescCtrl.text,
          if (billName.isNotEmpty) 'bill_photo': billName,
        },
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) throw Exception(content['message']);

      // If the API returns the new expense id, also store the bill against it.
      if (billName.isNotEmpty) {
        final dynamic d = content['data'];
        final newId =
            content['expenses_id'] ?? (d is Map ? d['expenses_id'] : null);
        if (newId != null) {
          await ExpenseBillUploader.saveToExpense(newId.toString(), billName);
        }
      }

      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _showAlert(
        'Error: ${e.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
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
          'Add New Expense',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.3,
          ),
        ),
        bottom: buildExpenseTabBar(_tabCtrl),
      ),
      bottomNavigationBar: _loadingData ? null : _buildSubmitBar(),
      body:
          _loadingData
              ? const Center(child: CircularProgressIndicator(color: _kPrimary))
              : IndexedStack(
                index: _tabCtrl.index,
                children: [
                  Form(
                    key: _formKey,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                      children: [
                        _buildSection(
                          'Category & Details',
                          Icons.category_rounded,
                          [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _buildTextField(
                                    'Voucher Number *',
                                    _voucherCtrl,
                                    isNumber: true,
                                    readOnly: true,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                      LengthLimitingTextInputFormatter(5),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildDateField(
                                    'Date *',
                                    _date,
                                    () => _pickDate(type: 'date'),
                                  ),
                                ),
                              ],
                            ),
                            _buildDropdown(
                              'Expense Category *',
                              _categories,
                              _selectedCategory,
                              'category_name',
                              _onCategoryChanged,
                            ),
                            if (_subCategories.isNotEmpty ||
                                _selectedCategory?['suggestion_type'] != 'None')
                              _buildDropdown(
                                'Subcategory *',
                                _subCategories,
                                _selectedSubCategory,
                                'name',
                                _onSubCategoryChanged,
                              ),
                            if (_creditDebit.isNotEmpty) _buildTypeBanner(),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildSection(
                          'Expense Timeline',
                          Icons.event_note_rounded,
                          [
                            Row(
                              children: [
                                Expanded(
                                  child: _buildDateField(
                                    'Expense From *',
                                    _expenseFromDate,
                                    () => _pickDate(type: 'from'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildDateField(
                                    'Expense To *',
                                    _expenseToDate,
                                    () => _pickDate(type: 'to'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _buildPlainDropdown(
                              'Mode of Payment *',
                              ['cash', 'gpay', 'cheque', 'upi', 'other'],
                              _selectedModeOfPayment,
                              (v) =>
                                  setState(() => _selectedModeOfPayment = v!),
                            ),
                            const SizedBox(height: 12),
                            _buildTextField(
                              'Description (Optional)',
                              _descCtrl,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildSection(
                          'Amount & Taxes',
                          Icons.payments_rounded,
                          [
                            _buildTextField(
                              'Amount *',
                              _amountCtrl,
                              isNumber: true,
                              prefix: '₹ ',
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildTextField(
                                    'Tax 1',
                                    _tax1Ctrl,
                                    isNumber: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildTextField(
                                    'Tax 2',
                                    _tax2Ctrl,
                                    isNumber: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildTextField(
                                    'Tax 3',
                                    _tax3Ctrl,
                                    isNumber: true,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildTextField(
                                    'GST Amount',
                                    _gstCtrl,
                                    isNumber: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildDateField(
                                    'GST Bill Date',
                                    _gstBillDate,
                                    () => _pickDate(type: 'gst'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildTextField(
                                    'GST Number',
                                    _gstNumberCtrl,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildTextField(
                                    'GST Desc',
                                    _gstDescCtrl,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildSection(
                          'Approvals & References',
                          Icons.verified_user_rounded,
                          [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _buildDropdown(
                              'Given By (Optional)',
                              _employees,
                              _selectedGivenBy,
                              'employee_name',
                              (v) => setState(() => _selectedGivenBy = v),
                            )),
                                const SizedBox(width: 8),
                                Expanded(child: _buildDropdown(
                              'Received By',
                              _employees,
                              _selectedGotBy,
                              'employee_name',
                              (v) => setState(() => _selectedGotBy = v),
                            )),
                              ],
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _buildDropdown(
                              _isCollectionCategory
                                  ? 'Verified By (Optional)'
                                  : 'Verified By *',
                              _employees,
                              _selectedVerifiedBy,
                              'employee_name',
                              (v) => setState(() => _selectedVerifiedBy = v),
                            )),
                                const SizedBox(width: 8),
                                Expanded(child: _buildDropdown(
                              _isCollectionCategory
                                  ? 'Approved By (Optional)'
                                  : 'Approved By *',
                              _employees,
                              _selectedApprovedBy,
                              'employee_name',
                              (v) => setState(() => _selectedApprovedBy = v),
                            )),
                              ],
                            ),
                            _buildDcDropdown(),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                  ExpenseBillTab(
                    pickedFile: _billFile,
                    busy: _saving,
                    onChanged: (f) => setState(() => _billFile = f),
                  ),
                ],
              ),
    );
  }

  // ── WIDGET BUILDERS ─────────────────────────────────────────────────────

  // ── Combo-style shared field look ───────────────────────────────────────
  InputDecoration _fieldDecoration({
    String? hint,
    String? prefixText,
    Widget? suffixIcon,
  }) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12, color: _kSubtext),
      prefixText: prefixText,
      prefixStyle: const TextStyle(fontSize: 12, color: _kSubtext),
      suffixIcon: suffixIcon,
      border: b(_kBorder),
      enabledBorder: b(_kBorder),
      focusedBorder: b(_kPrimary, 1.5),
      errorBorder: b(_kDanger),
      focusedErrorBorder: b(_kDanger, 1.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    );
  }

  Widget _buildLabel(String label) {
    final required = label.contains('*');
    final text = label.replaceAll('*', '').trim();
    return Row(
      children: [
        Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _kInk,
          ),
        ),
        if (required)
          const Text(
            ' *',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _kDanger,
            ),
          ),
      ],
    );
  }

  Widget _buildSection(String title, IconData icon, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color: _kInk.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Icon(icon, size: 18, color: _kPrimary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeBanner() {
    final isCredit = _creditDebit == 'credit';
    return Container(
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isCredit ? _kSuccessBg : _kDangerBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            isCredit ? Icons.arrow_downward : Icons.arrow_upward,
            color: isCredit ? _kSuccess : _kDanger,
            size: 16,
          ),
          const SizedBox(width: 8),
          Text(
            'Entry Type: ${_creditDebit.toUpperCase()}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isCredit ? _kSuccess : _kDanger,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller, {
    bool isNumber = false,
    String? prefix,
    List<TextInputFormatter>? inputFormatters,
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(label),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          readOnly: readOnly,
          enableInteractiveSelection: !readOnly,
          keyboardType:
              isNumber
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text,
          inputFormatters: inputFormatters,
          style: const TextStyle(fontSize: 13, color: _kInk),
          decoration: _fieldDecoration(prefixText: prefix).copyWith(
            filled: readOnly,
            fillColor: readOnly ? _kBg : null,
            suffixIcon:
                readOnly
                    ? const Icon(
                      Icons.lock_outline_rounded,
                      size: 16,
                      color: _kSubtext,
                    )
                    : null,
          ),
          validator:
              (v) =>
                  label.contains('*') && (v == null || v.isEmpty)
                      ? 'Required'
                      : null,
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildDateField(String label, DateTime date, VoidCallback onTap) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(label),
        const SizedBox(height: 4),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: _fieldDecoration(
              suffixIcon: const Icon(
                Icons.calendar_today_rounded,
                size: 16,
                color: _kSubtext,
              ),
            ),
            child: Text(
              _fmtDisplay(date),
              style: const TextStyle(fontSize: 13, color: _kInk),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildDropdown(
    String label,
    List<Map<String, dynamic>> items,
    Map<String, dynamic>? value,
    String displayKey,
    void Function(Map<String, dynamic>?) onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildLabel(label),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, constraints) {
              return Autocomplete<Map<String, dynamic>>(
                initialValue: TextEditingValue(
                  text: value?[displayKey]?.toString() ?? '',
                ),
                optionsBuilder: (text) {
                  if (text.text.isEmpty) return items;
                  return items.where(
                    (i) => (i[displayKey] ?? '')
                        .toString()
                        .toLowerCase()
                        .contains(text.text.toLowerCase()),
                  );
                },
                displayStringForOption: (o) => o[displayKey]?.toString() ?? '',
                onSelected: onChanged,
                fieldViewBuilder: (ctx, txtCtrl, fn, onSubmit) {
                  return TextFormField(
                    controller: txtCtrl,
                    focusNode: fn,
                    style: const TextStyle(fontSize: 13, color: _kInk),
                    decoration: _fieldDecoration(
                      hint: 'Search...',
                      suffixIcon: const Icon(
                        Icons.arrow_drop_down_rounded,
                        color: _kSubtext,
                      ),
                    ),
                    validator:
                        (v) =>
                            label.contains('*') && (v == null || v.isEmpty)
                                ? 'Required'
                                : null,
                  );
                },
                optionsViewBuilder: (context, onSelectedCb, opts) {
                  return Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      elevation: 4,
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: constraints.maxWidth,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 220),
                          child: ListView.builder(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            itemCount: opts.length,
                            itemBuilder: (ctx, i) {
                              final opt = opts.elementAt(i);
                              return InkWell(
                                onTap: () => onSelectedCb(opt),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  child: Text(
                                    opt[displayKey]?.toString() ?? '',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: _kInk,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPlainDropdown(
    String label,
    List<String> items,
    String value,
    void Function(String?) onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(label),
        const SizedBox(height: 4),
        DropdownButtonFormField<String>(
          value: value,
          isExpanded: true,
          icon: const Icon(Icons.arrow_drop_down_rounded, color: _kSubtext),
          style: const TextStyle(fontSize: 13, color: _kInk),
          items:
              items
                  .map(
                    (e) => DropdownMenuItem(
                      value: e,
                      child: Text(e.toUpperCase()),
                    ),
                  )
                  .toList(),
          onChanged: onChanged,
          decoration: _fieldDecoration(),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildDcDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('Distribution Center'),
        const SizedBox(height: 4),
        DropdownButtonFormField<String>(
          value: _selectedDcId.isEmpty ? null : _selectedDcId,
          isExpanded: true,
          icon: const Icon(Icons.arrow_drop_down_rounded, color: _kSubtext),
          style: const TextStyle(fontSize: 13, color: _kInk),
          items:
              _dcs
                  .map(
                    (e) => DropdownMenuItem(
                      value: e['dcm_id'].toString(),
                      child: Text(e['dcm_name'] ?? ''),
                    ),
                  )
                  .toList(),
          onChanged: (v) => setState(() => _selectedDcId = v ?? ''),
          decoration: _fieldDecoration(hint: 'Select'),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildSubmitBar() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: const BoxDecoration(
          color: _kWhite,
          border: Border(top: BorderSide(color: _kBorder)),
        ),
        child: _buildSaveButton(),
      ),
    );
  }

  Widget _buildSaveButton() {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        onPressed: _saving ? null : _save,
        style: ElevatedButton.styleFrom(
          backgroundColor: _kPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child:
            _saving
                ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                : const Text(
                  'Submit Expense',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
      ),
    );
  }
}
