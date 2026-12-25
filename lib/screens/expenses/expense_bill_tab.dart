// lib/screens/expense/expense_bill_tab.dart
// Shared "Expense Bill Upload" tab used by ExpenseAddScreen and ExpenseEditScreen.
// Replaces the old ExpenseUploadBottomsheet.
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import '../../services/image_processor.dart';

const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB);
const Color _kAccentBg = Color(0xFFEFF6FF);
const Color _kBlueTint = Color(0xFFF5F8FF);
const Color _kBlueLine = Color(0xFFD6E4FF);

/// 2-tab bar used in the AppBar `bottom:` of the add / edit screens.
PreferredSizeWidget buildExpenseTabBar(TabController controller) {
  return PreferredSize(
    preferredSize: const Size.fromHeight(49),
    child: Column(
      children: [
        TabBar(
          controller: controller,
          labelColor: _kPrimary,
          unselectedLabelColor: _kSubtext,
          indicatorColor: _kPrimary,
          indicatorWeight: 3,
          labelStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
          tabs: const [
            Tab(text: 'Expense Details'),
            Tab(text: 'Expense Bill Upload'),
          ],
        ),
        Container(height: 1, color: _kBorder),
      ],
    ),
  );
}

/// Processing + upload helpers (same pipeline the old bottom sheet used).
class ExpenseBillUploader {
  /// Watermarks / resizes the image, uploads it to ExpenseImageUpload.php
  /// and returns the saved file name / path.
  static Future<String> processAndUpload({
    required XFile file,
    required String reference,
  }) async {
    final api = ApiService();
    String empId = '';
    String empName = '';
    try {
      final profile = await api.getEmployeeProfile();
      empId = (profile['employee_id'] ?? '').toString();
      empName = (profile['name'] ?? '').toString();
    } catch (_) {}

    final location = await ImageProcessor.getCurrentLocation();
    final timestamp = ImageProcessor.formatTimestamp(DateTime.now());

    // Web-safe: read bytes from the XFile (no dart:io File needed).
    final bytes = await file.readAsBytes();
    final result = await ImageProcessor.smartProcessBytes(
      bytes: bytes,
      originalName: file.name,
      productId: reference,
      staff: StaffDetails(
        employeeId: empId,
        employeeName: empName,
        timestamp: timestamp,
        location: location,
      ),
    );

    return api.uploadExpenseBillImage(result.bytes, result.suggestedFileName);
  }

  /// Saves the uploaded file name against the expense in the DB.
  static Future<void> saveToExpense(String expenseId, String savedName) async {
    await ApiService().callApi(
      requestTag: 'update_expense_bill_photo',
      vcon: {'expenses_id': expenseId, 'bill_photo': savedName},
      requireAuth: true,
    );
  }
}

class ExpenseBillTab extends StatelessWidget {
  /// Image picked in this session (uploaded on Submit / Update).
  final XFile? pickedFile;

  /// Path already saved on the server (from the expense response).
  final String? existingPath;

  final ValueChanged<XFile?> onChanged;
  final bool busy;

  const ExpenseBillTab({
    super.key,
    required this.pickedFile,
    required this.onChanged,
    this.existingPath,
    this.busy = false,
  });

  Future<void> _pick() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 100,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final hasExisting = existingPath != null && existingPath!.trim().isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _kWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _kAccentBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.receipt_long_rounded,
                      size: 19,
                      color: _kPrimary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bill Photo',
                          style: TextStyle(
                            fontSize: 16,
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
                ],
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: busy ? null : _pick,
                child: Container(
                  height: 280,
                  decoration: BoxDecoration(
                    color: _kBlueTint,
                    border: Border.all(color: _kBlueLine, width: 1.5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: _preview(hasExisting),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                pickedFile != null
                    ? 'New photo selected — it will be uploaded when you save.'
                    : (hasExisting
                    ? 'Tap the image to replace the bill photo.'
                    : 'No bill photo attached yet.'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: _kSubtext),
              ),
              if (pickedFile != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: busy ? null : () => onChanged(null),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text('Remove selected photo'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _preview(bool hasExisting) {
    if (pickedFile != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          // XFile.path is a blob: URL on web (Image.file is unsupported there).
          kIsWeb
              ? Image.network(pickedFile!.path, fit: BoxFit.contain)
              : Image.file(File(pickedFile!.path), fit: BoxFit.contain),
          _changeChip(),
        ],
      );
    }
    if (hasExisting) {
      // Fetched through the image proxy, same pattern as stock / product icons.
      // Cache-buster changes every minute.
      final cacheBust = DateTime.now().millisecondsSinceEpoch ~/ 60000;
      final url =
          '${ApiService.expenseImageProxyUrl(existingPath!)}&v=$cacheBust';
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder:
                (_, child, progress) =>
            progress == null
                ? child
                : const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: _kPrimary,
                ),
              ),
            ),
            errorBuilder:
                (_, __, ___) => _placeholder(
              icon: Icons.broken_image_outlined,
              title: 'Could not load bill photo',
              sub: 'Tap to select a new one',
            ),
          ),
          _changeChip(),
        ],
      );
    }
    return _placeholder(
      icon: Icons.add_photo_alternate_rounded,
      title: 'Tap to select photo',
      sub: 'Choose the bill image from your gallery',
    );
  }

  Widget _changeChip() => Positioned(
    right: 10,
    bottom: 10,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.55),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.swap_horiz_rounded, size: 14, color: _kWhite),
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
  );

  Widget _placeholder({
    required IconData icon,
    required String title,
    required String sub,
  }) {
    return Center(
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
            child: Icon(icon, size: 26, color: _kPrimary),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _kPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(sub, style: const TextStyle(fontSize: 12, color: _kSubtext)),
        ],
      ),
    );
  }
}