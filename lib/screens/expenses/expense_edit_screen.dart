// lib/screens/expense/expense_edit_screen.dart
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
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
const Color _kNeutralTint = Color(0xFFF8FAFC);
const Color _kNeutralLine = Color(0xFFE2E8F0);

class ExpenseEditScreen extends StatefulWidget {
  final String expenseId;
  const ExpenseEditScreen({super.key, required this.expenseId});

  @override
  State<ExpenseEditScreen> createState() => _ExpenseEditScreenState();
}

class _ExpenseEditScreenState extends State<ExpenseEditScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  XFile? _billFile;
  final _api = ApiService();
  final _formKey = GlobalKey<FormState>();
  bool _loading = true;
  bool _saving = false;
  String? _error;

  // Dropdown Data
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _subCategories = [];
  List<Map<String, dynamic>> _dcs = [];

  // Selected Values
  Map<String, dynamic>? _expense;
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
    _tabCtrl = TabController(length: 2, vsync: this)..addListener(() {
      if (mounted) setState(() {});
    });
    _load();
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.callApi(
          requestTag: 'get_expense',
          vcon: {'expenses_id': widget.expenseId},
          requireAuth: true,
        ),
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

      final exp = results[0]['content']?['data']?[0] as Map<String, dynamic>?;
      final catData = results[1]['content']?['data'] as List? ?? [];
      final empData = results[2]['content']?['data'] as List? ?? [];
      final dcData = results[3]['content']?['data'] as List? ?? [];

      _categories = catData.map((e) => Map<String, dynamic>.from(e)).toList();
      _employees = empData.map((e) => Map<String, dynamic>.from(e)).toList();
      _dcs = dcData.map((e) => Map<String, dynamic>.from(e)).toList();

      // Resolve category first, so the async sub-category fetch can run
      // BEFORE setState (setState callback must never be async).
      Map<String, dynamic>? selectedCategory;
      Map<String, dynamic>? selectedSub;
      if (exp != null) {
        final catId = exp['category_id']?.toString();
        selectedCategory = _categories.firstWhere(
          (c) => c['category_id']?.toString() == catId,
          orElse: () => <String, dynamic>{},
        );

        final sugType =
            selectedCategory['suggestion_type']?.toString() ?? 'None';
        if (sugType != 'None') {
          await _fetchSubCategories(sugType);
          final subId = exp['sub_category_id']?.toString() ?? '';
          if (subId.isNotEmpty) {
            selectedSub = _subCategories.firstWhere(
              (s) => s['id']?.toString() == subId,
              orElse:
                  () => <String, dynamic>{
                    // Same fallback as web: use the saved name if the id
                    // is not present in the fetched list.
                    'id': subId,
                    'name': exp['sub_category']?.toString() ?? '',
                  },
            );
          }
        }
      }

      if (!mounted) return;

      setState(() {
        _expense = exp;

        if (exp != null) {
          // 1. Populate Basic Fields
          _voucherCtrl.text = exp['voucher_num']?.toString() ?? '';
          _descCtrl.text = exp['description']?.toString() ?? '';
          _tax1Ctrl.text = exp['tax_1']?.toString() ?? '0';
          _tax2Ctrl.text = exp['tax_2']?.toString() ?? '0';
          _tax3Ctrl.text = exp['tax_3']?.toString() ?? '0';
          _gstCtrl.text = exp['gst']?.toString() ?? '0';
          _gstNumberCtrl.text = exp['gst_number']?.toString() ?? '';
          _gstDescCtrl.text = exp['gst_description']?.toString() ?? '';
          _selectedModeOfPayment = exp['mode_of_payment']?.toString() ?? 'cash';
          _selectedDcId = exp['dc_id']?.toString() ?? '';

          // 2. Dates
          if (exp['date'] != null) {
            _date = DateTime.tryParse(exp['date'].toString()) ?? DateTime.now();
          }
          if (exp['expenses_from'] != null) {
            _expenseFromDate =
                DateTime.tryParse(exp['expenses_from'].toString()) ?? _date;
          }
          if (exp['expenses_to'] != null) {
            _expenseToDate =
                DateTime.tryParse(exp['expenses_to'].toString()) ?? _date;
          }
          if (exp['gst_bill_date'] != null) {
            _gstBillDate =
                DateTime.tryParse(exp['gst_bill_date'].toString()) ??
                DateTime.now();
          }

          // 3. Amount & Type
          final credit = double.tryParse(exp['credit']?.toString() ?? '0') ?? 0;
          final debit = double.tryParse(exp['debit']?.toString() ?? '0') ?? 0;
          _amountCtrl.text = (credit > 0 ? credit : debit).toString();
          _creditDebit = credit > 0 ? 'credit' : 'debit';

          // 4. Category & Subcategory
          _selectedCategory = selectedCategory;
          final categoryName =
              (selectedCategory?['category_name'] ?? '')
                  .toString()
                  .toLowerCase();
          _isCollectionCategory =
              categoryName.contains('collection') ||
              categoryName.contains('unresolved amount');
          _selectedSubCategory = selectedSub;

          // 5. Employee References
          String findEmpName(String? id, String? fallback) {
            if (id == null || id.isEmpty) return fallback ?? '';
            final emp = _employees.firstWhere(
              (e) => e['employee_id']?.toString() == id,
              orElse: () => <String, dynamic>{},
            );
            return emp['employee_name']?.toString() ?? fallback ?? '';
          }

          Map<String, dynamic>? ref(String idKey, String nameKey) {
            final id = exp[idKey]?.toString() ?? '';
            final name = exp[nameKey]?.toString();
            // "Got By" can be a supplier/customer (no employee id) – keep it
            // when only the name is saved, like the web version does.
            if (id.isEmpty && (name == null || name.isEmpty)) return null;
            return {'employee_id': id, 'employee_name': findEmpName(id, name)};
          }

          _selectedGivenBy = ref('given_id', 'given_name');
          _selectedGotBy = ref('got_id', 'got_name');
          _selectedVerifiedBy = ref('verified_id', 'verified_name');
          _selectedApprovedBy = ref('approved_id', 'approved_name');
        }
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

  Future<void> _fetchSubCategories(String type) async {
    _subCategories = [];
    try {
      Map<String, dynamic> response;
      if (type == 'Supplier') {
        response = await _api.callApi(
          requestTag: 'get_suppliers_list',
          vcon: {},
          requireAuth: true,
        );
        final list = response['content']?['supplier'] as List? ?? [];
        _subCategories =
            list
                .map<Map<String, dynamic>>(
                  (e) => {
                    'id': e['user_id']?.toString() ?? '',
                    'name':
                        '${e['first_name'] ?? ''} ${e['last_name'] ?? ''}'
                            .trim(),
                  },
                )
                .toList();
      } else if (type == 'Employee') {
        _subCategories =
            _employees
                .map<Map<String, dynamic>>(
                  (e) => {
                    'id': e['employee_id']?.toString() ?? '',
                    'name': e['employee_name'] ?? '',
                  },
                )
                .toList();
      } else if (type == 'Customer') {
        response = await _api.callApi(
          requestTag: 'user_dropdown_list',
          vcon: {},
          requireAuth: true,
        );
        final list = response['content']?['users'] as List? ?? [];
        _subCategories =
            list
                .map<Map<String, dynamic>>(
                  (e) => {
                    'id': e['user_id']?.toString() ?? '',
                    'name':
                        '${e['first_name'] ?? ''} ${e['last_name'] ?? ''}'
                            .trim(),
                  },
                )
                .toList();
      }
    } catch (_) {}
  }

  void _onCategoryChanged(Map<String, dynamic>? cat) {
    setState(() {
      _selectedCategory = cat;
      _selectedSubCategory = null;
      _subCategories = [];
      _selectedGotBy = null;

      _creditDebit = cat?['credit_debit']?.toString().toLowerCase() ?? '';
      final categoryName =
          (cat?['category_name'] ?? '').toString().toLowerCase();
      _isCollectionCategory =
          categoryName.contains('collection') ||
          categoryName.contains('unresolved amount');

      final sug = cat?['suggestion_type']?.toString() ?? 'None';
      if (sug != 'None') {
        _fetchSubCategories(sug);
      }
    });
  }

  void _onSubCategoryChanged(Map<String, dynamic>? subCat) {
    setState(() {
      _selectedSubCategory = subCat;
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
          _expenseFromDate = p;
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

    final voucher = _voucherCtrl.text.trim();
    if (voucher.isNotEmpty &&
        (voucher.length > 5 || int.tryParse(voucher) == null)) {
      _showAlert('Voucher number must be 1-5 digits only', isError: true);
      return;
    }

    setState(() => _saving = true);
    try {
      final data = await _api.callApi(
        requestTag: 'update_expense_entry',
        vcon: {
          'expenses_id': widget.expenseId,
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
        },
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) throw Exception(content['message']);

      // Upload a newly picked bill photo and save it against this expense.
      if (_billFile != null) {
        final savedName = await ExpenseBillUploader.processAndUpload(
          file: _billFile!,
          reference: widget.expenseId,
        );
        await ExpenseBillUploader.saveToExpense(widget.expenseId, savedName);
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
      appBar: _buildAppBar(),
      bottomNavigationBar:
          (_loading || _expense == null) ? null : _buildSubmitBar(),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading)
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    if (_error != null || _expense == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: _kSubtext),
            const SizedBox(height: 16),
            const Text(
              'Could not load expense',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(_error ?? '', style: const TextStyle(color: _kSubtext)),
            const SizedBox(height: 20),
            OutlinedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }

    // Bill path from the expense response (list / get_expense).
    final existingBill =
        (_expense?['bill_photo'] ?? _expense?['image_path'] ?? '').toString();

    return IndexedStack(
      index: _tabCtrl.index,
      children: [
        Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            children: [
              _buildSection('Category & Details', Icons.category_rounded, [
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
              ]),
              const SizedBox(height: 16),
              _buildSection('Expense Timeline', Icons.event_note_rounded, [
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
                  (v) => setState(() => _selectedModeOfPayment = v!),
                ),
                const SizedBox(height: 12),
                _buildTextField('Description (Optional)', _descCtrl),
              ]),
              const SizedBox(height: 16),
              _buildSection('Amount & Taxes', Icons.payments_rounded, [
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
                      child: _buildTextField('GST Number', _gstNumberCtrl),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: _buildTextField('GST Desc', _gstDescCtrl)),
                  ],
                ),
              ]),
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
        Column(
          children: [
            // Saved bill: show View / Download (hidden once a new photo is picked)
            if (existingBill.trim().isNotEmpty && _billFile == null)
              _buildExistingBillCard(existingBill.trim()),
            Expanded(
              child: ExpenseBillTab(
                pickedFile: _billFile,
                existingPath: existingBill,
                busy: _saving,
                onChanged: (f) => setState(() => _billFile = f),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── BILL VIEW / DOWNLOAD ────────────────────────────────────────────────
  void _viewBill(String bill) {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder:
            (_) => _BillPreviewScreen(
              url: ApiService.expenseImageProxyUrl(bill),
              onDownload: () => _downloadBill(bill),
            ),
      ),
    );
  }

  Future<void> _downloadBill(String bill) async {
    try {
      final uri = Uri.parse(ApiService.expenseImageProxyUrl(bill));
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _showAlert('Could not open download', isError: true);
    } catch (_) {
      _showAlert('Could not download bill photo', isError: true);
    }
  }

  Widget _buildExistingBillCard(String bill) {
    final url = ApiService.expenseImageProxyUrl(bill);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          // Tap thumbnail → image preview
          InkWell(
            onTap: () => _viewBill(bill),
            borderRadius: BorderRadius.circular(8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                url,
                width: 56,
                height: 56,
                fit: BoxFit.cover,
                errorBuilder:
                    (_, __, ___) => Container(
                      width: 56,
                      height: 56,
                      color: _kBg,
                      child: const Icon(
                        Icons.image_not_supported_outlined,
                        color: _kSubtext,
                      ),
                    ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Current bill photo',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
            ),
          ),
          IconButton(
            tooltip: 'View',
            onPressed: () => _viewBill(bill),
            icon: const Icon(Icons.visibility_outlined, color: _kPrimary),
            style: IconButton.styleFrom(backgroundColor: _kAccentBg),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Download',
            onPressed: () => _downloadBill(bill),
            icon: const Icon(Icons.download_rounded, color: _kSuccess),
            style: IconButton.styleFrom(backgroundColor: _kSuccessBg),
          ),
        ],
      ),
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
        child: SizedBox(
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
                      'Update Expense',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
          ),
        ),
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
      'Edit Expense',
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: _kInk,
        letterSpacing: -0.3,
      ),
    ),
    bottom: buildExpenseTabBar(_tabCtrl),
  );
}

// ─── Full-screen bill image preview ───────────────────────────────────────
class _BillPreviewScreen extends StatelessWidget {
  final String url;
  final VoidCallback onDownload;
  const _BillPreviewScreen({required this.url, required this.onDownload});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Bill Photo',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Download',
            icon: const Icon(Icons.download_rounded),
            onPressed: onDownload,
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 5,
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (ctx, child, progress) {
              if (progress == null) return child;
              return const Center(
                child: CircularProgressIndicator(color: Colors.white),
              );
            },
            errorBuilder:
                (_, __, ___) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Could not load bill photo',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
          ),
        ),
      ),
    );
  }
}
