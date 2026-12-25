// lib/widgets/business_type_toggle.dart
//
// Hyviun / Velon switch.
//  • BusinessTypeController – single shared state + API call
//    (request tag: update_employee_current_business_type)
//  • BusinessTypeToggle     – pill toggle, used in the sidebar and on the
//    Departments page. Both stay in sync via the shared controller.
//
// Assets (same ones the Universal Product screen uses):
//   assets/hyviun.png , assets/velon.jpeg

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';

class BusinessTypeOption {
  final String value; // sent to / received from the API
  final String label;
  final String asset;
  final Color color;
  const BusinessTypeOption({
    required this.value,
    required this.label,
    required this.asset,
    required this.color,
  });
}

const List<BusinessTypeOption> kBusinessTypeOptions = [
  BusinessTypeOption(
    value: 'hyviun',
    label: 'Hyviun',
    asset: 'assets/hyviun.png',
    color: Color(0xFF2563EB),
  ),
  BusinessTypeOption(
    value: 'velon',
    label: 'Velon',
    asset: 'assets/velon.jpeg',
    color: Color(0xFF7C3AED),
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
// CONTROLLER (singleton)
// ─────────────────────────────────────────────────────────────────────────────
class BusinessTypeController extends ChangeNotifier {
  BusinessTypeController._();
  static final BusinessTypeController instance = BusinessTypeController._();

  final ApiService _api = ApiService();

  String _current = 'hyviun';
  bool _saving = false;

  String get current => _current;
  bool get saving => _saving;

  /// Seed from the employee profile. `current_business_type` is saved at
  /// login (staff_login response) and updated whenever the toggle changes,
  /// so this always reflects what the employee last chose. Never overrides
  /// an in-flight change.
  void seedFromProfile(Map<String, dynamic> profile) {
    if (_saving) return;
    final v =
        (profile['current_business_type'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
    if (kBusinessTypeOptions.any((o) => o.value == v) && v != _current) {
      _current = v;
      notifyListeners();
    }
  }

  bool _isError(dynamic data) {
    if (data is! Map) return true;
    final content = data['content'];
    if (content == null) return true;
    if (content is Map && content['error'] == true) return true;
    return false;
  }

  /// Calls update_employee_current_business_type.
  /// Returns null on success, otherwise an error message.
  Future<String?> change(String newType) async {
    if (_saving || newType == _current) return null;

    final previous = _current;
    _current = newType; // optimistic
    _saving = true;
    notifyListeners();

    try {
      final profile = await _api.getEmployeeProfile();
      final employeeId = profile['employee_id']?.toString() ?? '';

      final data = await _api
          .callApi(
            requestTag: 'update_employee_current_business_type',
            vcon: {'employee_id': employeeId, 'current_business_type': newType},
          )
          .timeout(const Duration(seconds: 30));

      if (_isError(data)) {
        _current = previous;
        final msg =
            (data is Map && data['content'] is Map)
                ? data['content']['message']?.toString()
                : null;
        return (msg != null && msg.trim().isNotEmpty)
            ? msg
            : 'Failed to update business type';
      }

      // Trust the server's value when present.
      final saved =
          data['content']['data']?['current_business_type']
              ?.toString()
              .toLowerCase();
      if (saved != null && kBusinessTypeOptions.any((o) => o.value == saved)) {
        _current = saved;
      }
      // Remember it locally so it survives an app restart.
      await _api.saveCurrentBusinessType(_current);
      return null;
    } on TimeoutException {
      _current = previous;
      return 'The request timed out. Please try again.';
    } catch (e) {
      debugPrint('update business type error: $e');
      _current = previous;
      return 'Something went wrong. Please try again.';
    } finally {
      _saving = false;
      notifyListeners();
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TOGGLE WIDGET
// ─────────────────────────────────────────────────────────────────────────────
class BusinessTypeToggle extends StatelessWidget {
  /// Optional small heading above the pill (e.g. "Business").
  final String? title;

  /// Small version for app bars: no heading, tighter padding, and only the
  /// selected option shows its name (the other shows just its logo).
  final bool compact;

  /// Logos only, no names — for tight spots like the Departments app bar.
  final bool iconOnly;
  const BusinessTypeToggle({
    super.key,
    this.title,
    this.compact = false,
    this.iconOnly = false,
  });

  Future<void> _onSelect(BuildContext context, String value) async {
    final ctrl = BusinessTypeController.instance;
    final err = await ctrl.change(value);
    if (!context.mounted) return;
    final label =
        kBusinessTypeOptions.firstWhere((o) => o.value == value).label;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(err ?? 'Switched to $label'),
          backgroundColor:
              err == null ? const Color(0xFF10B981) : const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: BusinessTypeController.instance,
      builder: (context, _) {
        final ctrl = BusinessTypeController.instance;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Text(
                  title!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ),
            Container(
              padding: EdgeInsets.all((compact || iconOnly) ? 3 : 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F3F9),
                borderRadius: BorderRadius.circular(compact ? 12 : 14),
                border: Border.all(color: const Color(0xFFE4E8F0)),
              ),
              child: Row(
                mainAxisSize:
                    (compact || iconOnly) ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  for (final o in kBusinessTypeOptions)
                    if (compact || iconOnly)
                      _Segment(
                        option: o,
                        compact: true,
                        iconOnly: iconOnly,
                        selected: ctrl.current == o.value,
                        busy: ctrl.saving && ctrl.current == o.value,
                        onTap:
                            ctrl.saving
                                ? null
                                : () => _onSelect(context, o.value),
                      )
                    else
                      Expanded(
                        child: _Segment(
                          option: o,
                          selected: ctrl.current == o.value,
                          busy: ctrl.saving && ctrl.current == o.value,
                          onTap:
                              ctrl.saving
                                  ? null
                                  : () => _onSelect(context, o.value),
                        ),
                      ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Segment extends StatelessWidget {
  final BusinessTypeOption option;
  final bool selected;
  final bool busy;
  final bool compact;
  final bool iconOnly;
  final VoidCallback? onTap;
  const _Segment({
    required this.option,
    required this.selected,
    required this.busy,
    required this.onTap,
    this.compact = false,
    this.iconOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding:
            iconOnly
                ? const EdgeInsets.all(4)
                : compact
                ? const EdgeInsets.symmetric(horizontal: 5, vertical: 3)
                : const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color:
                selected ? option.color.withOpacity(0.55) : Colors.transparent,
            width: 1.2,
          ),
          boxShadow:
              selected
                  ? [
                    BoxShadow(
                      color: option.color.withOpacity(0.15),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                  : null,
        ),
        child: Row(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: iconOnly ? 28 : (compact ? 20 : 24),
              height: iconOnly ? 28 : (compact ? 20 : 24),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: option.color.withOpacity(0.35)),
              ),
              child: ClipOval(
                child:
                    busy
                        ? Padding(
                          padding: const EdgeInsets.all(5),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: option.color,
                          ),
                        )
                        : Image.asset(
                          option.asset,
                          fit: BoxFit.cover,
                          errorBuilder:
                              (_, __, ___) => Icon(
                                Icons.storefront_outlined,
                                size: 14,
                                color: option.color,
                              ),
                        ),
              ),
            ),
            if (!iconOnly && (!compact || selected))
              SizedBox(width: compact ? 4 : 7),
            if (!iconOnly && (!compact || selected))
              Flexible(
                child: Text(
                  option.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 11 : 13,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? option.color : const Color(0xFF6B7280),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// BUSINESS LOGO AVATAR
// Round logo of the employee's current business (Hyviun / Velon). Used in
// place of the name-initials avatar; updates live when the toggle changes.
// ─────────────────────────────────────────────────────────────────────────────
class BusinessTypeLogo extends StatelessWidget {
  final double size;
  const BusinessTypeLogo({super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: BusinessTypeController.instance,
      builder: (context, _) {
        final option = kBusinessTypeOptions.firstWhere(
          (o) => o.value == BusinessTypeController.instance.current,
          orElse: () => kBusinessTypeOptions.first,
        );
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Container(
            key: ValueKey(option.value),
            width: size,
            height: size,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
            ),
            child: ClipOval(
              child: Image.asset(
                option.asset,
                fit: BoxFit.cover,
                errorBuilder:
                    (_, __, ___) => Icon(
                      Icons.storefront_outlined,
                      size: size * 0.55,
                      color: option.color,
                    ),
              ),
            ),
          ),
        );
      },
    );
  }
}
