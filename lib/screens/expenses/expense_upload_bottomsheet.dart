// lib/screens/expense/expense_upload_bottomsheet.dart
// UI restyled to match ExpenseReportScreen (blue theme). Logic/API unchanged.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import '../../services/image_processor.dart'; // Required for ImageProcessor

// ─── Design Tokens ────────────────────────────────────────────────────────
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB);
const Color _kSuccess = Color(0xFF16A34A);
const Color _kDanger = Color(0xFFDC2626);
const Color _kAccentBg = Color(0xFFEFF6FF);
const Color _kBlueTint = Color(0xFFF5F8FF);
const Color _kBlueLine = Color(0xFFD6E4FF);

class ExpenseUploadBottomsheet extends StatefulWidget {
  final String expenseId;
  const ExpenseUploadBottomsheet({super.key, required this.expenseId});

  @override
  State<ExpenseUploadBottomsheet> createState() =>
      _ExpenseUploadBottomsheetState();
}

class _ExpenseUploadBottomsheetState extends State<ExpenseUploadBottomsheet> {
  final _api = ApiService();
  final _picker = ImagePicker();

  File? _image;
  bool _uploading = false;

  // Session data for the image watermark
  String _employeeId = '';
  String _employeeName = '';

  @override
  void initState() {
    super.initState();
    _loadEmployeeProfile();
  }

  Future<void> _loadEmployeeProfile() async {
    try {
      final profile = await _api.getEmployeeProfile();
      if (mounted) {
        setState(() {
          _employeeId = profile['employee_id'] ?? '';
          _employeeName = profile['name'] ?? '';
        });
      }
    } catch (_) {}
  }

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

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 100,
    );
    if (picked != null) {
      setState(() => _image = File(picked.path));
    }
  }

  Future<void> _upload() async {
    if (_image == null) return;
    setState(() => _uploading = true);

    try {
      // 1. Get GPS location before processing (Same as StockEntry)
      final location = await ImageProcessor.getCurrentLocation();
      final timestamp = ImageProcessor.formatTimestamp(DateTime.now());

      // 2. Run smartProcess — handles resizing, white bg, staff badge (name/id/time/location)
      final result = await ImageProcessor.smartProcess(
        file: _image!,
        productId: widget.expenseId, // Passing expenseId as reference
        staff: StaffDetails(
          employeeId: _employeeId,
          employeeName: _employeeName,
          timestamp: timestamp,
          location: location,
        ),
      );

      debugPrint(
        '[ImageProcessor] actions=${result.actions} '
        '${result.originalSize ~/ 1024}KB → ${result.outputSize ~/ 1024}KB',
      );

      // 3. Upload file using the new ApiService method
      final savedName = await _api.uploadExpenseBillImage(
        result.bytes,
        result.suggestedFileName,
      );

      // 4. Save the reference to the DB via WEB_API
      await _api.callApi(
        requestTag: 'update_expenses_bill_photo',
        vcon: {'expenses_id': widget.expenseId, 'bill_photo': savedName},
        requireAuth: true,
      );

      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Bill photo uploaded successfully'),
            backgroundColor: _kSuccess,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      _showAlert('Upload failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  // ── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // drag handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _kBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _buildHeader(),
                const SizedBox(height: 16),
                _buildPicker(),
                const SizedBox(height: 18),
                _buildUploadButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.receipt_long_rounded,
            size: 19,
            color: _kWhite,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Upload Bill Photo',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                  letterSpacing: -0.3,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Attach the bill for this expense',
                style: TextStyle(fontSize: 12, color: _kSubtext),
              ),
            ],
          ),
        ),
        InkWell(
          onTap: _uploading ? null : () => Navigator.pop(context),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              color: Color(0xFFF5F6FA),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.close_rounded, size: 18, color: _kSubtext),
          ),
        ),
      ],
    );
  }

  Widget _buildPicker() {
    return GestureDetector(
      onTap: _uploading ? null : _pickImage,
      child: Container(
        height: 200,
        decoration: BoxDecoration(
          color: _kBlueTint,
          border: Border.all(color: _kBlueLine, width: 1.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child:
            _image != null
                ? ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.file(_image!, fit: BoxFit.cover),
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.55),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.swap_horiz_rounded,
                                size: 14,
                                color: _kWhite,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Change',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _kWhite,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )
                : Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: const BoxDecoration(
                          color: _kAccentBg,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add_photo_alternate_rounded,
                          size: 26,
                          color: _kPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Tap to select photo',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _kPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Choose the bill image from your gallery',
                        style: TextStyle(fontSize: 12, color: _kSubtext),
                      ),
                    ],
                  ),
                ),
      ),
    );
  }

  Widget _buildUploadButton() {
    return SizedBox(
      height: 50,
      child: ElevatedButton(
        onPressed: _image == null || _uploading ? null : _upload,
        style: ElevatedButton.styleFrom(
          backgroundColor: _kPrimary,
          foregroundColor: _kWhite,
          disabledBackgroundColor: _kPrimary.withOpacity(0.35),
          disabledForegroundColor: _kWhite,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child:
            _uploading
                ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                )
                : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.cloud_upload_rounded, size: 19),
                    SizedBox(width: 8),
                    Text(
                      'Upload Photo',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
      ),
    );
  }
}
