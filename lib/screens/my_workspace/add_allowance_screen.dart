// lib/screens/allowance/add_allowance_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// ADD ALLOWANCE SCREEN – Complete Implementation
//
// APIs used:
//   • create_allowance           → create new allowance entry
//   • get_vehicle_list           → vehicle dropdown options
//   • get_employees_session      → employee autocomplete for "Other Vehicle"
//   • get_purchase_cluster       → purchase lines for Purchase task
//   • get_clusters               → delivery clusters for Delivery task
//   • AllowanceImageUpload.php   → multipart image upload
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';
import '../../services/image_processor.dart';

// ──────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS (Reused from main screen)
// ──────────────────────────────────────────────────────────────────────────────

const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kCard = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF4F46E5);
const Color _kSuccess = Color(0xFF16A34A);
const Color _kDanger = Color(0xFFDC2626);
const Color _kWarning = Color(0xFFD97706);
const Color _kInfo = Color(0xFF2563EB);
const double _kRadius = 14.0;

// ──────────────────────────────────────────────────────────────────────────────
// DATA MODELS (Copied from main screen)
// ──────────────────────────────────────────────────────────────────────────────

class VehicleOption {
  final String name;
  VehicleOption({required this.name});
  factory VehicleOption.fromJson(Map<String, dynamic> json) =>
      VehicleOption(name: json['vehicle_name']?.toString() ?? '');
}

class PurchaseLine {
  final String name;
  PurchaseLine({required this.name});
  factory PurchaseLine.fromJson(Map<String, dynamic> json) =>
      PurchaseLine(name: json['line_name']?.toString() ?? '');
}

class DeliveryCluster {
  final String name;
  DeliveryCluster({required this.name});
  factory DeliveryCluster.fromJson(Map<String, dynamic> json) =>
      DeliveryCluster(name: json['name']?.toString() ?? '');
}

class EmployeeSuggestion {
  final String employeeId;
  final String employeeName;
  EmployeeSuggestion({required this.employeeId, required this.employeeName});
  factory EmployeeSuggestion.fromJson(Map<String, dynamic> json) =>
      EmployeeSuggestion(
        employeeId: json['employee_id']?.toString() ?? '',
        employeeName: json['employee_name']?.toString() ?? '',
      );
  String get displayName => '$employeeName ($employeeId)';
}

// ──────────────────────────────────────────────────────────────────────────────
// API SERVICE (Standalone copy for Add Allowance screen)
// ──────────────────────────────────────────────────────────────────────────────

class AddAllowanceApiService {
  final ApiService _api = ApiService();

  String getImageUrl(String fileName) {
    return ApiService.allowanceImageProxyUrl(fileName);
  }

  Future<String> uploadAllowanceImage(
    List<int> imageBytes,
    String fileName,
  ) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(ApiService.allowanceImageUploadUrl),
    );
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    try {
      final streamedResponse = await request.send();
      final responseBytes = await streamedResponse.stream.toBytes();
      final responseData = utf8.decode(responseBytes);

      if (streamedResponse.statusCode != 200) {
        throw Exception('HTTP error: ${streamedResponse.statusCode}');
      }

      final jsonStart = responseData.indexOf('{');
      final jsonEnd = responseData.lastIndexOf('}') + 1;

      if (jsonStart == -1 || jsonEnd <= jsonStart) {
        throw Exception('No JSON found in response: $responseData');
      }

      final cleanJson = responseData.substring(jsonStart, jsonEnd);
      final jsonData = jsonDecode(cleanJson);

      if (jsonData['error'] == true) {
        throw Exception(jsonData['message'] ?? 'Upload failed');
      }

      final saved = (jsonData['fileName'] as String?)?.trim();
      if (saved == null || saved.isEmpty) {
        throw Exception('Server did not return a fileName');
      }

      return saved;
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createAllowance(
    Map<String, dynamic> vcon,
  ) async {
    return await _api.createAllowance(vcon);
  }

  Future<List<VehicleOption>> getVehicleList() async {
    final data = await _api.getVehicleList();
    return data.map((e) => VehicleOption.fromJson(e)).toList();
  }

  Future<List<EmployeeSuggestion>> getEmployeesForAllowance() async {
    final data = await _api.getEmployeesForAllowance();
    return data.map((e) => EmployeeSuggestion.fromJson(e)).toList();
  }

  Future<List<PurchaseLine>> getPurchaseLines() async {
    final data = await _api.getPurchaseLines();
    return data.map((e) => PurchaseLine.fromJson(e)).toList();
  }

  Future<List<DeliveryCluster>> getDeliveryClusters() async {
    final data = await _api.getDeliveryClusters();
    return data.map((e) => DeliveryCluster.fromJson(e)).toList();
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// ADD ALLOWANCE SCREEN
// ──────────────────────────────────────────────────────────────────────────────

class AddAllowanceScreen extends StatefulWidget {
  const AddAllowanceScreen({
    super.key,
    required this.employeeId,
    required this.employeeName,
    this.onSaved,
  });

  final String employeeId;
  final String employeeName;
  final VoidCallback? onSaved;

  @override
  State<AddAllowanceScreen> createState() => _AddAllowanceScreenState();
}

class _AddAllowanceScreenState extends State<AddAllowanceScreen> {
  final AddAllowanceApiService _api = AddAllowanceApiService();
  final ImagePicker _picker = ImagePicker();

  // ── Form Controllers ────────────────────────────────────────────────────
  final TextEditingController _openingKmCtrl = TextEditingController();
  final TextEditingController _closingKmCtrl = TextEditingController();
  final TextEditingController _startingTimeCtrl = TextEditingController();
  final TextEditingController _closingTimeCtrl = TextEditingController();
  final TextEditingController _otherVehicleCtrl = TextEditingController();

  // ── Form Selection State ──────────────────────────────────────────────
  String? _selectedDcmType;
  String? _selectedTask;
  String? _selectedLineName;
  String? _selectedVehicle;
  EmployeeSuggestion? _selectedOtherEmployee;

  // ── Image State ────────────────────────────────────────────────────────
  String? _uploadedOpeningImage;
  String? _uploadedClosingImage;
  Uint8List? _pickedOpeningImageBytes;
  Uint8List? _pickedClosingImageBytes;
  bool _hasNewOpeningImage = false;
  bool _hasNewClosingImage = false;

  // ── UI State ───────────────────────────────────────────────────────────
  bool _isSaving = false;
  String? _statusMessage;
  bool _statusIsError = false;

  // ── Lookup Lists ──────────────────────────────────────────────────────
  List<VehicleOption> _vehicles = [];
  List<EmployeeSuggestion> _employees = [];
  List<PurchaseLine> _purchaseLines = [];
  List<DeliveryCluster> _deliveryClusters = [];
  bool _loadingLookups = true;

  // ── Employee Autocomplete ─────────────────────────────────────────────
  List<EmployeeSuggestion> _filteredEmployees = [];
  bool _showEmployeeDropdown = false;
  final LayerLink _otherVehicleLayerLink = LayerLink();
  final FocusNode _otherVehicleFocusNode = FocusNode();
  final GlobalKey _otherVehicleFieldKey = GlobalKey();
  OverlayEntry? _employeeOverlayEntry;
  bool _suppressListener = false;

  @override
  void initState() {
    super.initState();
    _otherVehicleCtrl.addListener(_onOtherVehicleTextChanged);
    _loadLookups();
  }

  @override
  void dispose() {
    _openingKmCtrl.dispose();
    _closingKmCtrl.dispose();
    _startingTimeCtrl.dispose();
    _closingTimeCtrl.dispose();
    _otherVehicleCtrl.dispose();
    _otherVehicleCtrl.removeListener(_onOtherVehicleTextChanged);
    _removeEmployeeOverlay();
    _otherVehicleFocusNode.dispose();
    super.dispose();
  }

  // ── Lookup Loading ──────────────────────────────────────────────────────

  Future<void> _loadLookups() async {
    try {
      _vehicles = await _api.getVehicleList();
    } catch (e) {
      print('Error loading vehicles: $e');
    }
    try {
      _employees = await _api.getEmployeesForAllowance();
    } catch (e) {
      print('Error loading employees: $e');
    }
    try {
      _purchaseLines = await _api.getPurchaseLines();
    } catch (e) {
      print('Error loading purchase lines: $e');
    }
    try {
      _deliveryClusters = await _api.getDeliveryClusters();
    } catch (e) {
      print('Error loading delivery clusters: $e');
    }

    if (mounted) setState(() => _loadingLookups = false);
  }

  // ── Employee Overlay Management ──────────────────────────────────────

  void _removeEmployeeOverlay() {
    _employeeOverlayEntry?.remove();
    _employeeOverlayEntry = null;
    _showEmployeeDropdown = false;
  }

  void _showEmployeeOverlay() {
    _removeEmployeeOverlay();

    final renderBox =
        _otherVehicleFieldKey.currentContext?.findRenderObject() as RenderBox?;
    final width = renderBox?.size.width ?? 300;

    _employeeOverlayEntry = OverlayEntry(
      builder:
          (overlayContext) => Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    _removeEmployeeOverlay();
                    _otherVehicleFocusNode.unfocus();
                    setState(() {});
                  },
                ),
              ),
              Positioned(
                width: width,
                child: CompositedTransformFollower(
                  link: _otherVehicleLayerLink,
                  showWhenUnlinked: false,
                  offset: const Offset(0, 50),
                  child: Material(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      decoration: BoxDecoration(
                        color: _kWhite,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _kBorder),
                      ),
                      constraints: const BoxConstraints(maxHeight: 200),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: _filteredEmployees.length,
                        separatorBuilder:
                            (_, __) => Divider(
                              height: 1,
                              color: _kBorder,
                              indent: 12,
                              endIndent: 12,
                            ),
                        itemBuilder:
                            (_, i) => ListTile(
                              title: Text(
                                _filteredEmployees[i].displayName,
                                style: const TextStyle(fontSize: 13),
                              ),
                              onTap: () {
                                final employee = _filteredEmployees[i];

                                _suppressListener = true;
                                _otherVehicleCtrl.text = employee.employeeName;
                                _otherVehicleCtrl
                                    .selection = TextSelection.collapsed(
                                  offset: employee.employeeName.length,
                                );
                                _suppressListener = false;

                                _selectedOtherEmployee = employee;
                                _removeEmployeeOverlay();
                                _otherVehicleFocusNode.unfocus();
                                setState(() {});
                              },
                            ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
    );

    Overlay.of(context).insert(_employeeOverlayEntry!);
    _showEmployeeDropdown = true;
  }

  void _onOtherVehicleTextChanged() {
    if (_suppressListener) return;

    final query = _otherVehicleCtrl.text;
    _selectedOtherEmployee = null;

    if (query.isEmpty) {
      _filteredEmployees = [];
      _removeEmployeeOverlay();
      return;
    }

    _filteredEmployees =
        _employees
            .where(
              (e) =>
                  e.employeeName.toLowerCase().contains(query.toLowerCase()) ||
                  e.employeeId.toLowerCase().contains(query.toLowerCase()),
            )
            .toList();

    if (_filteredEmployees.isNotEmpty && _otherVehicleFocusNode.hasFocus) {
      _showEmployeeOverlay();
    } else {
      _removeEmployeeOverlay();
    }
  }

  // ── Image Picker ──────────────────────────────────────────────────────

  Future<void> _pickImage(String type) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ImageSourceSheet(),
    );
    if (source == null) return;

    final XFile? picked = await _picker.pickImage(source: source);
    if (picked == null) return;

    final Uint8List rawBytes = await picked.readAsBytes();

    setState(() {
      if (type == 'opening') {
        _pickedOpeningImageBytes = rawBytes;
        _uploadedOpeningImage = null;
        _statusMessage = 'Processing image…';
      } else {
        _pickedClosingImageBytes = rawBytes;
        _uploadedClosingImage = null;
        _statusMessage = 'Processing image…';
      }
      _statusIsError = false;
    });

    try {
      final location = await ImageProcessor.getCurrentLocation();
      final timestamp = ImageProcessor.formatTimestamp(DateTime.now());

      final result = await ImageProcessor.smartProcessBytes(
        bytes: rawBytes,
        originalName: picked.name,
        productId: 'allowance_${type}',
        staff: StaffDetails(
          employeeId: widget.employeeId,
          employeeName: widget.employeeName,
          timestamp: timestamp,
          location: location,
        ),
      );

      final savedName = await _api.uploadAllowanceImage(
        result.bytes,
        result.suggestedFileName,
      );

      setState(() {
        if (type == 'opening') {
          _uploadedOpeningImage = savedName;
          _hasNewOpeningImage = true;
        } else {
          _uploadedClosingImage = savedName;
          _hasNewClosingImage = true;
        }
        _statusMessage = 'Image uploaded ✓';
        _statusIsError = false;
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'Upload failed: $e';
        _statusIsError = true;
        if (type == 'opening') {
          _pickedOpeningImageBytes = null;
        } else {
          _pickedClosingImageBytes = null;
        }
      });
    }
  }

  void _showImagePreview(String type) {
    final bytes =
        type == 'opening' ? _pickedOpeningImageBytes : _pickedClosingImageBytes;
    final name =
        type == 'opening' ? _uploadedOpeningImage : _uploadedClosingImage;

    if (bytes == null && name == null) return;

    showDialog(
      context: context,
      builder:
          (_) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                  child:
                      bytes != null
                          ? Image.memory(bytes, fit: BoxFit.contain)
                          : Image.network(
                            _api.getImageUrl(name!),
                            fit: BoxFit.contain,
                            errorBuilder:
                                (_, __, ___) => const Padding(
                                  padding: EdgeInsets.all(32),
                                  child: Icon(
                                    Icons.broken_image,
                                    size: 48,
                                    color: _kSubtext,
                                  ),
                                ),
                          ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text(
                          'Close',
                          style: TextStyle(color: _kSubtext),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          _pickImage(type);
                        },
                        icon: const Icon(Icons.camera_alt_rounded, size: 14),
                        label: const Text('Update Image'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kPrimary,
                          foregroundColor: _kWhite,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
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

  // ── Save ──────────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (_selectedDcmType == null || _selectedDcmType!.isEmpty) {
      setState(() {
        _statusMessage = 'Select DCM Type';
        _statusIsError = true;
      });
      return;
    }
    if (_selectedTask == null || _selectedTask!.isEmpty) {
      setState(() {
        _statusMessage = 'Select Task';
        _statusIsError = true;
      });
      return;
    }
    if (_selectedVehicle == null || _selectedVehicle!.isEmpty) {
      setState(() {
        _statusMessage = 'Select Vehicle';
        _statusIsError = true;
      });
      return;
    }
    if (_selectedVehicle == 'other' && _otherVehicleCtrl.text.isEmpty) {
      setState(() {
        _statusMessage = 'Enter employee name';
        _statusIsError = true;
      });
      return;
    }

    final openingKm = double.tryParse(_openingKmCtrl.text);
    final closingKm = double.tryParse(_closingKmCtrl.text);
    if (openingKm == null || closingKm == null) {
      setState(() {
        _statusMessage = 'Enter valid KM values';
        _statusIsError = true;
      });
      return;
    }
    if (closingKm < openingKm) {
      setState(() {
        _statusMessage = 'Closing KM cannot be less than Opening KM';
        _statusIsError = true;
      });
      return;
    }

    final startingTime = _startingTimeCtrl.text;
    final closingTime = _closingTimeCtrl.text;
    if (startingTime.isNotEmpty &&
        closingTime.isNotEmpty &&
        startingTime.compareTo(closingTime) >= 0) {
      setState(() {
        _statusMessage = 'Closing time must be after starting time';
        _statusIsError = true;
      });
      return;
    }

    if (_uploadedOpeningImage == null) {
      setState(() {
        _statusMessage = 'Upload Opening KM image';
        _statusIsError = true;
      });
      return;
    }
    if (_uploadedClosingImage == null) {
      setState(() {
        _statusMessage = 'Upload Closing KM image';
        _statusIsError = true;
      });
      return;
    }

    String vehicleName = _selectedVehicle!;
    if (vehicleName == 'other') {
      final selectedName = _selectedOtherEmployee?.employeeName.trim();
      vehicleName =
          (selectedName != null && selectedName.isNotEmpty)
              ? selectedName
              : _otherVehicleCtrl.text.trim();
    }

    String? lineName;
    if (_selectedTask == 'Purchase' || _selectedTask == 'Delivery') {
      lineName = _selectedLineName;
      if (lineName == null || lineName.isEmpty) {
        setState(() {
          _statusMessage = 'Select Line';
          _statusIsError = true;
        });
        return;
      }
    }

    final now = DateTime.now();
    final date =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final vcon = {
      'date': date,
      'employee_id': widget.employeeId,
      'employee_name': widget.employeeName,
      'dcm_type': _selectedDcmType,
      'task_name': _selectedTask,
      if (lineName != null) 'line_name': lineName,
      'vehicle_name': vehicleName,
      'opening_km': openingKm,
      'closing_km': closingKm,
      'opening_km_image': _uploadedOpeningImage,
      'closing_km_image': _uploadedClosingImage,
      if (startingTime.isNotEmpty) 'starting_time': '$startingTime:00',
      if (closingTime.isNotEmpty) 'closing_time': '$closingTime:00',
      'created_by_id': widget.employeeId,
      'created_by_name': widget.employeeName,
    };

    setState(() {
      _isSaving = true;
      _statusMessage = 'Saving…';
      _statusIsError = false;
    });

    try {
      await _api.createAllowance(vcon);
      setState(() {
        _isSaving = false;
        _statusMessage = 'Allowance created ✓';
        _statusIsError = false;
      });
      widget.onSaved?.call();
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) Navigator.pop(context);
      });
    } catch (e) {
      setState(() {
        _isSaving = false;
        _statusMessage = 'Error: $e';
        _statusIsError = true;
      });
    }
  }

  // ── BUILD ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isTaskPurchase = _selectedTask == 'Purchase';
    final isTaskDelivery = _selectedTask == 'Delivery';
    final showLine = isTaskPurchase || isTaskDelivery;
    final isOtherVehicle = _selectedVehicle == 'other';

    return Scaffold(
      backgroundColor: _kWhite,
      appBar: _buildAppBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Form Fields ──────────────────────────────────────────────
            _buildRadioGroup(
              'DCM Type *',
              ['Milk', 'Non-Milk', 'Others'],
              _selectedDcmType,
              (v) => setState(() => _selectedDcmType = v),
            ),
            const SizedBox(height: 16),

            _buildRadioGroup(
              'Task Name *',
              ['Purchase', 'Delivery', 'Others'],
              _selectedTask,
              (v) => setState(() {
                _selectedTask = v;
                _selectedLineName = null;
              }),
            ),
            const SizedBox(height: 12),

            if (showLine) ...[_buildLineDropdown(), const SizedBox(height: 12)],

            _buildDropdown(
              'Vehicle Name *',
              ['other', ..._vehicles.map((v) => v.name)],
              _selectedVehicle,
              (v) => setState(() {
                _selectedVehicle = v;
                if (v != 'other') {
                  _otherVehicleCtrl.clear();
                  _selectedOtherEmployee = null;
                }
              }),
              labelMap: {'other': 'Other Vehicle'},
              loading: _loadingLookups,
            ),
            const SizedBox(height: 12),

            if (isOtherVehicle) ...[
              _buildOtherVehicleField(),
              const SizedBox(height: 12),
            ],

            Row(
              children: [
                Expanded(
                  child: _buildTextField(
                    'Opening KM *',
                    _openingKmCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildTextField(
                    'Closing KM *',
                    _closingKmCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _buildTimeField('Starting Time', _startingTimeCtrl),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildTimeField('Closing Time', _closingTimeCtrl),
                ),
              ],
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: _buildImageUpload(
                    'Opening KM Image *',
                    _pickedOpeningImageBytes,
                    _uploadedOpeningImage,
                    () => _pickImage('opening'),
                    () => _showImagePreview('opening'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildImageUpload(
                    'Closing KM Image *',
                    _pickedClosingImageBytes,
                    _uploadedClosingImage,
                    () => _pickImage('closing'),
                    () => _showImagePreview('closing'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ── Status Message ───────────────────────────────────────────
            if (_statusMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (_statusIsError ? _kDanger : _kSuccess).withOpacity(
                    0.08,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      _statusIsError
                          ? Icons.error_outline
                          : Icons.check_circle_outline,
                      size: 16,
                      color: _statusIsError ? _kDanger : _kSuccess,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          color: _statusIsError ? _kDanger : _kSuccess,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // ── Action Buttons ───────────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      side: const BorderSide(color: _kBorder),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: _kSubtext),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kPrimary,
                      foregroundColor: _kWhite,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child:
                        _isSaving
                            ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: _kWhite,
                                strokeWidth: 2,
                              ),
                            )
                            : const Text(
                              'Save',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ──────────────────────────────────────────────────────────────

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
    title: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF4F46E5), Color(0xFF4338CA)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(Icons.add_circle_outline, size: 17, color: _kWhite),
        ),
        const SizedBox(width: 10),
        const Text(
          'Add Allowance',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.3,
          ),
        ),
      ],
    ),
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Form Widgets ──────────────────────────────────────────────────────

  Widget _buildRadioGroup(
    String label,
    List<String> options,
    String? selected,
    Function(String) onChanged,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: _kInk,
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children:
            options.map((opt) {
              final isSelected = selected == opt;
              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(opt),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isSelected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        size: 18,
                        color: isSelected ? _kPrimary : _kSubtext,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          opt,
                          style: TextStyle(
                            fontSize: 13,
                            color: isSelected ? _kInk : _kSubtext,
                            fontWeight:
                                isSelected ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
      ),
    ],
  );

  Widget _buildDropdown(
    String label,
    List<String> items,
    String? selected,
    Function(String) onChanged, {
    Map<String, String>? labelMap,
    bool loading = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: _kInk,
        ),
      ),
      const SizedBox(height: 4),
      Container(
        height: 44,
        padding: loading ? const EdgeInsets.symmetric(horizontal: 12) : null,
        alignment: loading ? Alignment.centerLeft : null,
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kBorder),
        ),
        child:
            loading
                ? Row(
                  children: const [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _kSubtext,
                      ),
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Loading…',
                      style: TextStyle(fontSize: 13, color: _kSubtext),
                    ),
                  ],
                )
                : DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: selected,
                    isExpanded: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    style: const TextStyle(fontSize: 13, color: _kInk),
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: _kSubtext,
                    ),
                    items:
                        items.map((item) {
                          final display = labelMap?[item] ?? item;
                          return DropdownMenuItem(
                            value: item,
                            child: Text(display.isEmpty ? 'Select' : display),
                          );
                        }).toList(),
                    onChanged: (v) {
                      if (v != null) onChanged(v);
                    },
                  ),
                ),
      ),
    ],
  );

  Widget _buildLineDropdown() {
    final items =
        _selectedTask == 'Purchase'
            ? _purchaseLines.map((l) => l.name).toList()
            : _deliveryClusters.map((l) => l.name).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Line Name *',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _kInk,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          height: 44,
          decoration: BoxDecoration(
            color: _kBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _kBorder),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _selectedLineName,
              isExpanded: true,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              style: const TextStyle(fontSize: 13, color: _kInk),
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: _kSubtext,
              ),
              hint: const Text(
                'Select Line',
                style: TextStyle(color: _kSubtext),
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('Select Line')),
                ...items.map(
                  (item) => DropdownMenuItem(value: item, child: Text(item)),
                ),
              ],
              onChanged:
                  (v) => setState(() {
                    _selectedLineName = v;
                  }),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOtherVehicleField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Other Vehicle Name *',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: _kInk,
        ),
      ),
      const SizedBox(height: 4),
      CompositedTransformTarget(
        link: _otherVehicleLayerLink,
        child: TextField(
          key: _otherVehicleFieldKey,
          controller: _otherVehicleCtrl,
          focusNode: _otherVehicleFocusNode,
          style: const TextStyle(fontSize: 13, color: _kInk),
          decoration: InputDecoration(
            hintText: 'Type to search employees…',
            hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
            filled: true,
            fillColor: _kBg,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kPrimary, width: 1.5),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _buildTextField(
    String label,
    TextEditingController ctrl, {
    TextInputType keyboardType = TextInputType.text,
    List<TextInputFormatter>? inputFormatters,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: _kInk,
        ),
      ),
      const SizedBox(height: 4),
      TextField(
        controller: ctrl,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        style: const TextStyle(fontSize: 13, color: _kInk),
        decoration: InputDecoration(
          filled: true,
          fillColor: _kBg,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kPrimary, width: 1.5),
          ),
        ),
      ),
    ],
  );

  Widget _buildTimeField(String label, TextEditingController ctrl) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: _kInk,
        ),
      ),
      const SizedBox(height: 4),
      GestureDetector(
        onTap: () async {
          final time = await showTimePicker(
            context: context,
            initialTime: TimeOfDay.now(),
          );
          if (time != null) {
            setState(() {
              ctrl.text =
                  '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
            });
          }
        },
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: _kBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _kBorder),
          ),
          child: Row(
            children: [
              Icon(Icons.access_time_rounded, size: 18, color: _kSubtext),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ctrl.text.isEmpty ? 'Select time' : ctrl.text,
                  style: TextStyle(
                    fontSize: 13,
                    color: ctrl.text.isEmpty ? _kSubtext : _kInk,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _buildImageUpload(
    String label,
    Uint8List? pickedBytes,
    String? uploadedName,
    VoidCallback onPick,
    VoidCallback onPreview,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: _kInk,
        ),
      ),
      const SizedBox(height: 4),
      GestureDetector(
        onTap:
            (pickedBytes != null || uploadedName != null) ? onPreview : onPick,
        child: Container(
          height: 80,
          width: double.infinity,
          decoration: BoxDecoration(
            color: _kBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _kBorder),
          ),
          child:
              (pickedBytes != null || uploadedName != null)
                  ? ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child:
                        pickedBytes != null
                            ? Image.memory(pickedBytes, fit: BoxFit.cover)
                            : Image.network(
                              _api.getImageUrl(uploadedName!),
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => _buildPlaceholder(),
                            ),
                  )
                  : _buildPlaceholder(),
        ),
      ),
    ],
  );

  Widget _buildPlaceholder() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.camera_alt_rounded,
          size: 28,
          color: _kSubtext.withOpacity(0.5),
        ),
        const SizedBox(height: 4),
        Text(
          'Tap to upload',
          style: TextStyle(fontSize: 11, color: _kSubtext.withOpacity(0.7)),
        ),
      ],
    ),
  );
}

// ──────────────────────────────────────────────────────────────────────────────
// IMAGE SOURCE SHEET
// ──────────────────────────────────────────────────────────────────────────────

class _ImageSourceSheet extends StatelessWidget {
  const _ImageSourceSheet();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: _kWhite,
      borderRadius: BorderRadius.circular(20),
    ),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: _kBorder,
                borderRadius: BorderRadius.circular(2),
              ),
              margin: const EdgeInsets.only(bottom: 8),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.camera_alt_rounded, color: _kPrimary),
              ),
              title: const Text(
                'Take Photo',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _kInfo.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.photo_library_rounded, color: _kInfo),
              ),
              title: const Text(
                'Choose from Gallery',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    ),
  );
}
