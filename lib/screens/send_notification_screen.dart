// lib/screens/send_notification_screen.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_service.dart';
import '../models/customer_model.dart';
import '../models/notification_model.dart';

class SendNotificationScreen extends StatefulWidget {
  final List<Customer> customers;

  const SendNotificationScreen({super.key, required this.customers});

  @override
  State<SendNotificationScreen> createState() => _SendNotificationScreenState();
}

class _SendNotificationScreenState extends State<SendNotificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final ApiService _apiService = ApiService();

  bool _isSending = false;
  File? _imageFile;
  String? _imageName;

  // Specific category fields
  bool _specificCategory = false;
  List<dynamic> _categories = [];
  String? _selectedCategoryId;
  String? _selectedProductId;
  String? _selectedOfferId;
  DateTime _spuDate = DateTime.now();
  DateTime _offerDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _apiService.getCategories();
      setState(() {
        _categories = categories;
      });
    } catch (e) {
      debugPrint('Error loading categories: $e');
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);

    if (pickedFile != null) {
      setState(() {
        _imageFile = File(pickedFile.path);
        _imageName = pickedFile.name;
      });
    }
  }

  Future<String?> _uploadImage() async {
    if (_imageFile == null) return null;

    try {
      final bytes = await _imageFile!.readAsBytes();
      return await _apiService.uploadImage(bytes, _imageName ?? 'image.jpg');
    } catch (e) {
      debugPrint('Upload error: $e');
      return null;
    }
  }

  Future<void> _sendNotification() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSending = true);

    try {
      String? uploadedImageName;
      if (_imageFile != null) {
        uploadedImageName = await _uploadImage();
      }

      NotificationData notification;

      if (_specificCategory && _selectedProductId != null) {
        // SPU Product
        notification = NotificationData(
          title: _titleController.text,
          content: _contentController.text,
          imageName: uploadedImageName,
          customers: widget.customers,
          spuId: _selectedProductId,
          productId: _selectedProductId,
          spuDate: _spuDate.toIso8601String().split('T')[0],
        );
      } else if (_specificCategory && _selectedOfferId != null) {
        // Offer Product
        notification = NotificationData(
          title: _titleController.text,
          content: _contentController.text,
          imageName: uploadedImageName,
          customers: widget.customers,
          offerId: _selectedOfferId,
          productId: _selectedOfferId,
          offerDate: _offerDate.toIso8601String().split('T')[0],
        );
      } else {
        // Regular notification
        notification = NotificationData(
          title: _titleController.text,
          content: _contentController.text,
          imageName: uploadedImageName,
          customers: widget.customers,
        );
      }

      await _apiService.sendNotification(notification);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Notifications sent successfully!')),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Send Push Notification'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Selected Customers Count
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.people, color: Colors.blue.shade700),
                    const SizedBox(width: 8),
                    Text(
                      '${widget.customers.length} customers selected',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Title
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'Enter notification title',
                  border: OutlineInputBorder(),
                ),
                validator:
                    (value) =>
                        value?.isEmpty == true ? 'Title is required' : null,
              ),
              const SizedBox(height: 16),

              // Content
              TextFormField(
                controller: _contentController,
                decoration: const InputDecoration(
                  labelText: 'Content',
                  hintText: 'Enter notification message',
                  border: OutlineInputBorder(),
                ),
                maxLines: 4,
                validator:
                    (value) =>
                        value?.isEmpty == true ? 'Content is required' : null,
              ),
              const SizedBox(height: 16),

              // Image Picker
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.image, color: Colors.blue.shade700),
                      title: const Text('Add Image (Optional)'),
                      trailing: IconButton(
                        icon: const Icon(Icons.add_photo_alternate),
                        onPressed: _pickImage,
                      ),
                    ),
                    if (_imageFile != null)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Image.file(
                          _imageFile!,
                          height: 150,
                          fit: BoxFit.cover,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Specific Category Section
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Specific Category'),
                      subtitle: const Text(
                        'Send notification with product/offer details',
                      ),
                      value: _specificCategory,
                      onChanged:
                          (value) => setState(() => _specificCategory = value),
                    ),
                    if (_specificCategory) ...[
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            // Category Dropdown
                            DropdownButtonFormField<String>(
                              decoration: const InputDecoration(
                                labelText: 'Product Category',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('Select a category'),
                                ),
                                ..._categories.map(
                                  (cat) => DropdownMenuItem(
                                    value: cat.id.toString(),
                                    child: Text(cat.name),
                                  ),
                                ),
                              ],
                              onChanged:
                                  (value) => setState(
                                    () => _selectedCategoryId = value,
                                  ),
                            ),
                            const SizedBox(height: 16),

                            // SPU Date
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'SPU Date',
                                border: OutlineInputBorder(),
                              ),
                              readOnly: true,
                              onTap: () async {
                                final date = await showDatePicker(
                                  context: context,
                                  initialDate: _spuDate,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2030),
                                );
                                if (date != null)
                                  setState(() => _spuDate = date);
                              },
                              controller: TextEditingController(
                                text: _spuDate.toIso8601String().split('T')[0],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Offer Date
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'Offer Date',
                                border: OutlineInputBorder(),
                              ),
                              readOnly: true,
                              onTap: () async {
                                final date = await showDatePicker(
                                  context: context,
                                  initialDate: _offerDate,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2030),
                                );
                                if (date != null)
                                  setState(() => _offerDate = date);
                              },
                              controller: TextEditingController(
                                text:
                                    _offerDate.toIso8601String().split('T')[0],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Send Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isSending ? null : _sendNotification,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade700,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child:
                      _isSending
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                          : const Text(
                            'Send Notification',
                            style: TextStyle(fontSize: 16),
                          ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
