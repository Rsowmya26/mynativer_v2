// lib/screens/filter_screen.dart
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../models/filter_model.dart';
import '../models/catalog_models.dart';

class FilterScreen extends StatefulWidget {
  final FilterState currentFilters;
  final List<SavedFilter> savedFilters;

  const FilterScreen({
    super.key,
    required this.currentFilters,
    required this.savedFilters,
  });

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
  late FilterState _filters;

  List<Category> _categories = [];
  List<Product> _products = [];
  List<Cluster> _clusters = [];
  List<Team> _teams = [];
  List<SavedFilter> _savedFilters = [];

  bool _loading = true;
  int _selectedCategoryIndex = 0;

  final _filterCategories = [
    'User Type',
    'Team',
    'Purchase Type',
    'Category',
    'Product',
    'Cluster',
    'Customer Group',
    'Order Pattern',
    'Other',
    'Bought Category',
    'Not Bought Category',
    'Saved Filters',
  ];

  final List<IconData> _categoryIcons = [
    Icons.person,
    Icons.people,
    Icons.shopping_cart,
    Icons.category,
    Icons.production_quantity_limits,
    Icons.location_on,
    Icons.group,
    Icons.schedule,
    Icons.tune,
    Icons.check_circle,
    Icons.cancel,
    Icons.save,
  ];

  @override
  void initState() {
    super.initState();
    _filters = FilterState(
      userType: widget.currentFilters.userType,
      teamId: widget.currentFilters.teamId,
      milkBuyerType: widget.currentFilters.milkBuyerType,
      categoryId: widget.currentFilters.categoryId,
      productId: widget.currentFilters.productId,
      clusterId: widget.currentFilters.clusterId,
      customerGroup: widget.currentFilters.customerGroup,
      minTotalPurchase: widget.currentFilters.minTotalPurchase,
      maxTotalPurchase: widget.currentFilters.maxTotalPurchase,
      minArpu: widget.currentFilters.minArpu,
      maxArpu: widget.currentFilters.maxArpu,
      minAov: widget.currentFilters.minAov,
      maxAov: widget.currentFilters.maxAov,
      minOrderCount: widget.currentFilters.minOrderCount,
      maxOrderCount: widget.currentFilters.maxOrderCount,
      daysSincePurchase: widget.currentFilters.daysSincePurchase,
      orderPattern: widget.currentFilters.orderPattern,
      comboBuyers: widget.currentFilters.comboBuyers,
      appOrdersOnly: widget.currentFilters.appOrdersOnly,
      categoryBought: widget.currentFilters.categoryBought,
      categoryNotBought: widget.currentFilters.categoryNotBought,
    );
    _savedFilters = List.from(widget.savedFilters);
    _loadData();
  }

  Future<void> _loadData() async {
    final api = ApiService();
    try {
      final categories = await api.getCategories();
      final products = await api.getAllProducts();
      final clusters = await api.getClusters();
      final teams = await api.getTeams();

      setState(() {
        _categories = categories;
        _products = products;
        _clusters = clusters;
        _teams = teams;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      debugPrint('Error loading filter data: $e');
    }
  }

  void _applyFilters() {
    Navigator.pop(context, _filters);
  }

  Future<void> _saveFilter() async {
    final nameController = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Save Filter'),
            content: TextField(
              controller: nameController,
              decoration: const InputDecoration(hintText: 'Enter filter name'),
              autofocus: true,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed:
                    () => Navigator.pop(context, nameController.text.trim()),
                child: const Text('Save'),
              ),
            ],
          ),
    );

    if (result != null && result.isNotEmpty) {
      try {
        final api = ApiService();
        await api.saveFilter(result, _filters);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Filter "$result" saved')));
        // Refresh saved filters
        final updatedFilters = await api.getSavedFilters();
        setState(() {
          _savedFilters = updatedFilters;
        });
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _applySavedFilter(SavedFilter filter) {
    final newFilters = FilterState();
    final data = filter.filterData;

    newFilters.userType = data['user_type']?.toString() ?? 'app_installed';
    newFilters.teamId = data['team_id']?.toString() ?? '';
    newFilters.milkBuyerType = data['milk_buyer_type']?.toString() ?? '';
    newFilters.categoryId = data['category_id']?.toString() ?? '';
    newFilters.productId = data['product_id']?.toString() ?? '';
    newFilters.clusterId = data['cluster_id']?.toString() ?? '';
    newFilters.customerGroup = data['customer_group']?.toString() ?? '';
    newFilters.minTotalPurchase = data['min_total_purchase']?.toString() ?? '';
    newFilters.maxTotalPurchase = data['max_total_purchase']?.toString() ?? '';
    newFilters.minArpu = data['min_arpu']?.toString() ?? '';
    newFilters.maxArpu = data['max_arpu']?.toString() ?? '';
    newFilters.minAov = data['min_aov']?.toString() ?? '';
    newFilters.maxAov = data['max_aov']?.toString() ?? '';
    newFilters.minOrderCount = data['min_order_count']?.toString() ?? '';
    newFilters.maxOrderCount = data['max_order_count']?.toString() ?? '';
    newFilters.daysSincePurchase =
        data['days_since_purchase']?.toString() ?? '';
    newFilters.orderPattern = data['order_pattern']?.toString() ?? '';
    newFilters.comboBuyers =
        data['combo_buyers'] == true || data['combo_buyers'] == 1;
    newFilters.appOrdersOnly =
        data['app_orders_only'] == true || data['app_orders_only'] == 1;
    newFilters.categoryBought = data['category_bought']?.toString() ?? '';
    newFilters.categoryNotBought =
        data['category_not_bought']?.toString() ?? '';

    setState(() {
      _filters = newFilters;
    });

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Applied: ${filter.name}')));
    Navigator.pop(context, _filters);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Advanced Filters'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _saveFilter,
            tooltip: 'Save Filter',
          ),
        ],
      ),
      body:
          _loading
              ? const Center(child: CircularProgressIndicator())
              : Row(
                children: [
                  // Left Sidebar - Categories
                  Container(
                    width: 140,
                    color: Colors.grey.shade50,
                    child: ListView.builder(
                      itemCount: _filterCategories.length,
                      itemBuilder: (context, index) {
                        final isSelected = _selectedCategoryIndex == index;
                        return ListTile(
                          leading: Icon(_categoryIcons[index], size: 20),
                          title: Text(
                            _filterCategories[index],
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                            ),
                          ),
                          selected: isSelected,
                          selectedTileColor: Colors.blue.shade50,
                          onTap:
                              () => setState(
                                () => _selectedCategoryIndex = index,
                              ),
                        );
                      },
                    ),
                  ),

                  // Right Panel - Filter Options
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: _buildFilterPanel(),
                    ),
                  ),
                ],
              ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.grey.shade300, blurRadius: 4)],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 16),
            ElevatedButton(
              onPressed: _applyFilters,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade700,
              ),
              child: const Text('Apply Filters'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterPanel() {
    switch (_selectedCategoryIndex) {
      case 0:
        return _buildUserTypePanel();
      case 1:
        return _buildTeamPanel();
      case 2:
        return _buildPurchaseTypePanel();
      case 3:
        return _buildCategoryPanel();
      case 4:
        return _buildProductPanel();
      case 5:
        return _buildClusterPanel();
      case 6:
        return _buildCustomerGroupPanel();
      case 7:
        return _buildOrderPatternPanel();
      case 8:
        return _buildOtherPanel();
      case 9:
        return _buildBoughtCategoryPanel();
      case 10:
        return _buildNotBoughtCategoryPanel();
      case 11:
        return _buildSavedFiltersPanel();
      default:
        return Container();
    }
  }

  Widget _buildUserTypePanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'User Type',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        RadioListTile<String>(
          title: const Text('All Users'),
          value: 'all',
          groupValue: _filters.userType,
          onChanged: (value) => setState(() => _filters.userType = value!),
        ),
        RadioListTile<String>(
          title: Row(
            children: [
              Icon(Icons.mobile_friendly, color: Colors.green, size: 20),
              const SizedBox(width: 8),
              const Text('App Installed Users'),
            ],
          ),
          subtitle: const Text('Has FCM token'),
          value: 'app_installed',
          groupValue: _filters.userType,
          onChanged: (value) => setState(() => _filters.userType = value!),
        ),
        RadioListTile<String>(
          title: Row(
            children: [
              Icon(Icons.mobile_off, color: Colors.orange, size: 20),
              const SizedBox(width: 8),
              const Text('App Installation Targets'),
            ],
          ),
          subtitle: const Text('No FCM token — potential installs'),
          value: 'app_target',
          groupValue: _filters.userType,
          onChanged: (value) => setState(() => _filters.userType = value!),
        ),
      ],
    );
  }

  Widget _buildTeamPanel() {
    if (_teams.isEmpty) return const Center(child: CircularProgressIndicator());

    final selectedTeams =
        _filters.teamId.split(',').where((s) => s.isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Teams',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        ..._teams.map(
          (team) => CheckboxListTile(
            title: Text(team.name),
            value: selectedTeams.contains(team.id),
            onChanged: (checked) {
              setState(() {
                if (checked == true) {
                  selectedTeams.add(team.id);
                } else {
                  selectedTeams.remove(team.id);
                }
                _filters.teamId = selectedTeams.join(',');
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPurchaseTypePanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Purchase Type',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        RadioListTile<String>(
          title: const Text('All Types'),
          value: '',
          groupValue: _filters.milkBuyerType,
          onChanged: (value) => setState(() => _filters.milkBuyerType = value!),
        ),
        RadioListTile<String>(
          title: const Text('Milk Only'),
          value: 'milk_only',
          groupValue: _filters.milkBuyerType,
          onChanged: (value) => setState(() => _filters.milkBuyerType = value!),
        ),
        RadioListTile<String>(
          title: const Text('Non-Milk Only'),
          value: 'non_milk_only',
          groupValue: _filters.milkBuyerType,
          onChanged: (value) => setState(() => _filters.milkBuyerType = value!),
        ),
        RadioListTile<String>(
          title: const Text('Both Milk and Non-Milk'),
          value: 'both',
          groupValue: _filters.milkBuyerType,
          onChanged: (value) => setState(() => _filters.milkBuyerType = value!),
        ),
      ],
    );
  }

  Widget _buildCategoryPanel() {
    if (_categories.isEmpty)
      return const Center(child: CircularProgressIndicator());

    final selectedCategories =
        _filters.categoryId.split(',').where((s) => s.isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Categories',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        ..._categories.map(
          (cat) => CheckboxListTile(
            title: Text(cat.name),
            value: selectedCategories.contains(cat.id),
            onChanged: (checked) {
              setState(() {
                if (checked == true) {
                  selectedCategories.add(cat.id);
                } else {
                  selectedCategories.remove(cat.id);
                }
                _filters.categoryId = selectedCategories.join(',');
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildProductPanel() {
    if (_products.isEmpty)
      return const Center(child: CircularProgressIndicator());

    final selectedProducts =
        _filters.productId.split(',').where((s) => s.isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Products',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        ..._products.map(
          (product) => CheckboxListTile(
            title: Text(product.name),
            value: selectedProducts.contains(product.productId),
            onChanged: (checked) {
              setState(() {
                if (checked == true) {
                  selectedProducts.add(product.productId);
                } else {
                  selectedProducts.remove(product.productId);
                }
                _filters.productId = selectedProducts.join(',');
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildClusterPanel() {
    if (_clusters.isEmpty)
      return const Center(child: CircularProgressIndicator());

    final selectedClusters =
        _filters.clusterId.split(',').where((s) => s.isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Clusters',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        ..._clusters.map(
          (cluster) => CheckboxListTile(
            title: Text(cluster.name),
            value: selectedClusters.contains(cluster.id),
            onChanged: (checked) {
              setState(() {
                if (checked == true) {
                  selectedClusters.add(cluster.id);
                } else {
                  selectedClusters.remove(cluster.id);
                }
                _filters.clusterId = selectedClusters.join(',');
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCustomerGroupPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Customer Group',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        RadioListTile<String>(
          title: const Text('All Groups'),
          value: '',
          groupValue: _filters.customerGroup,
          onChanged: (value) => setState(() => _filters.customerGroup = value!),
        ),
        RadioListTile<String>(
          title: const Text('Premium'),
          value: '1',
          groupValue: _filters.customerGroup,
          onChanged: (value) => setState(() => _filters.customerGroup = value!),
        ),
        RadioListTile<String>(
          title: const Text('Elite'),
          value: '2',
          groupValue: _filters.customerGroup,
          onChanged: (value) => setState(() => _filters.customerGroup = value!),
        ),
        RadioListTile<String>(
          title: const Text('Starter'),
          value: '3',
          groupValue: _filters.customerGroup,
          onChanged: (value) => setState(() => _filters.customerGroup = value!),
        ),
      ],
    );
  }

  Widget _buildOrderPatternPanel() {
    final patterns = [
      'month_start',
      'month_end',
      'weekend',
      'weekday',
      'sunday',
    ];
    final labels = ['Month Start', 'Month End', 'Weekend', 'Weekday', 'Sunday'];
    final selectedPatterns =
        _filters.orderPattern.split(',').where((s) => s.isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Order Pattern',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        ...List.generate(
          patterns.length,
          (i) => CheckboxListTile(
            title: Text(labels[i]),
            value: selectedPatterns.contains(patterns[i]),
            onChanged: (checked) {
              setState(() {
                if (checked == true) {
                  selectedPatterns.add(patterns[i]);
                } else {
                  selectedPatterns.remove(patterns[i]);
                }
                _filters.orderPattern = selectedPatterns.join(',');
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildOtherPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Other Filters',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        CheckboxListTile(
          title: const Text('Combo Buyers Only'),
          value: _filters.comboBuyers,
          onChanged:
              (value) => setState(() => _filters.comboBuyers = value ?? false),
        ),
        CheckboxListTile(
          title: const Text('App Orders Only'),
          value: _filters.appOrdersOnly,
          onChanged:
              (value) =>
                  setState(() => _filters.appOrdersOnly = value ?? false),
        ),
        const Divider(height: 32),
        _buildRangeField(
          'Purchase Amount Range',
          _filters.minTotalPurchase,
          _filters.maxTotalPurchase,
          (min, max) => setState(() {
            _filters.minTotalPurchase = min;
            _filters.maxTotalPurchase = max;
          }),
        ),
        _buildRangeField(
          'ARPU Range',
          _filters.minArpu,
          _filters.maxArpu,
          (min, max) => setState(() {
            _filters.minArpu = min;
            _filters.maxArpu = max;
          }),
        ),
        _buildRangeField(
          'Average Order Value',
          _filters.minAov,
          _filters.maxAov,
          (min, max) => setState(() {
            _filters.minAov = min;
            _filters.maxAov = max;
          }),
        ),
        _buildRangeField(
          'Order Count Range',
          _filters.minOrderCount,
          _filters.maxOrderCount,
          (min, max) => setState(() {
            _filters.minOrderCount = min;
            _filters.maxOrderCount = max;
          }),
        ),
        const SizedBox(height: 16),
        TextField(
          decoration: const InputDecoration(
            labelText: 'Days Since Purchase',
            border: OutlineInputBorder(),
          ),
          keyboardType: TextInputType.number,
          onChanged:
              (value) => setState(() => _filters.daysSincePurchase = value),
        ),
      ],
    );
  }

  Widget _buildBoughtCategoryPanel() {
    if (_categories.isEmpty)
      return const Center(child: CircularProgressIndicator());

    final selectedCategories =
        _filters.categoryBought.split(',').where((s) => s.isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(Icons.info, color: Colors.blue.shade700),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Users who have purchased ALL selected categories within the date range.',
                  style: TextStyle(fontSize: 12, color: Colors.blue.shade700),
                ),
              ),
            ],
          ),
        ),
        ..._categories.map(
          (cat) => CheckboxListTile(
            title: Text(cat.name),
            value: selectedCategories.contains(cat.id),
            onChanged: (checked) {
              setState(() {
                if (checked == true) {
                  selectedCategories.add(cat.id);
                } else {
                  selectedCategories.remove(cat.id);
                }
                _filters.categoryBought = selectedCategories.join(',');
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildNotBoughtCategoryPanel() {
    if (_categories.isEmpty)
      return const Center(child: CircularProgressIndicator());

    final selectedCategories =
        _filters.categoryNotBought
            .split(',')
            .where((s) => s.isNotEmpty)
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(Icons.info, color: Colors.red.shade700),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Users who have NOT purchased any of the selected categories within the date range.',
                  style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                ),
              ),
            ],
          ),
        ),
        ..._categories.map(
          (cat) => CheckboxListTile(
            title: Text(cat.name),
            value: selectedCategories.contains(cat.id),
            onChanged: (checked) {
              setState(() {
                if (checked == true) {
                  selectedCategories.add(cat.id);
                } else {
                  selectedCategories.remove(cat.id);
                }
                _filters.categoryNotBought = selectedCategories.join(',');
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSavedFiltersPanel() {
    if (_savedFilters.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.save, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text('No saved filters yet'),
            SizedBox(height: 8),
            Text('Create filters and save them for later use'),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Saved Filters',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        ..._savedFilters.map(
          (filter) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(filter.name),
              subtitle: Text('${filter.filterData.length} filters'),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder:
                        (context) => AlertDialog(
                          title: const Text('Delete Filter'),
                          content: Text('Delete "${filter.name}"?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text(
                                'Delete',
                                style: TextStyle(color: Colors.red),
                              ),
                            ),
                          ],
                        ),
                  );
                  if (confirm == true) {
                    try {
                      final api = ApiService();
                      await api.deleteFilter(filter.id);
                      final updated = await api.getSavedFilters();
                      setState(() => _savedFilters = updated);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Filter deleted')),
                      );
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Error: $e'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  }
                },
              ),
              onTap: () => _applySavedFilter(filter),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRangeField(
    String label,
    String minValue,
    String maxValue,
    Function(String, String) onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(
                  labelText: 'Min',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                onChanged: (value) => onChanged(value, maxValue),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                decoration: const InputDecoration(
                  labelText: 'Max',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                onChanged: (value) => onChanged(minValue, value),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
