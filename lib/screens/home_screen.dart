// lib/screens/home_screen.dart
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../config/department_config.dart';
import '../providers/active_modules_notifier.dart';
import '../services/api_service.dart';
import 'customers_screen.dart';
import 'daily_report_screen.dart';
import 'my_sop/my_sop_screen.dart';
import 'natostat_screen.dart';
import 'notification_dashboard_screen.dart';
import 'sop_manager/sop_manager_screen.dart';
import 'employee_sop/employee_screen.dart';
import 'employee_sop/employee_sop_report_screen.dart';
import 'departments/hr_department_screen.dart';
import 'departments/crm_department_screen.dart';
import 'departments/sales_department_screen.dart';
import 'departments/operations_department_screen.dart';
import 'departments/admin_department_screen.dart';
import 'departments/procurement_department_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ROOT SHELL — holds the 3-tab bottom nav (SOP | Home | Departments)
// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// HomeScreen wraps itself in a ChangeNotifierProvider so every widget in the
// tree (dept screens, departments page) can watch ActiveModulesNotifier.
// ─────────────────────────────────────────────────────────────────────────────
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ActiveModulesNotifier(ApiService()),
      child: const _HomeScreenRoot(),
    );
  }
}

class _HomeScreenRoot extends StatefulWidget {
  const _HomeScreenRoot();

  @override
  State<_HomeScreenRoot> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<_HomeScreenRoot>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 1; // start on Home
  bool _sidebarOpen = false;
  bool _isLoggingOut = false;
  late AnimationController _sidebarCtrl;
  late Animation<double> _sidebarSlide;
  late Animation<double> _sidebarFade;

  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);

  final ApiService _apiService = ApiService();
  String _employeeName = '';

  @override
  void initState() {
    super.initState();
    _sidebarCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _sidebarSlide = Tween<double>(begin: -1.0, end: 0.0).animate(
      CurvedAnimation(parent: _sidebarCtrl, curve: Curves.easeOutCubic),
    );
    _sidebarFade = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _sidebarCtrl, curve: Curves.easeOut));
    _loadEmployeeName();
    // Fetch fresh active modules from API every time the app opens.
    // ActiveModulesNotifier broadcasts the result to all dept screens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ActiveModulesNotifier>().refresh();
    });
  }

  @override
  void dispose() {
    _sidebarCtrl.dispose();
    super.dispose();
  }

  void openSidebar() {
    setState(() => _sidebarOpen = true);
    _sidebarCtrl.forward();
    HapticFeedback.lightImpact();
  }

  void closeSidebar() {
    _sidebarCtrl.reverse().then((_) {
      if (mounted) setState(() => _sidebarOpen = false);
    });
  }

  Future<void> _loadEmployeeName() async {
    final profile = await _apiService.getEmployeeProfile();
    if (mounted) {
      setState(() => _employeeName = profile['name'] ?? '');
    }
  }

  void switchTab(int index) {
    if (!mounted) return;
    setState(() => _currentIndex = index);
  }

  // home_screen.dart - _handleLogout method

  Future<void> _handleLogout() async {
    // Close sidebar first
    closeSidebar();
    await Future.delayed(const Duration(milliseconds: 320));

    if (!mounted) return;

    // Show loading indicator
    setState(() => _isLoggingOut = true);

    try {
      // ✅ Call logout API (clears token on server)
      await _apiService.logoutEmployee();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Logged out successfully',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
            backgroundColor: _success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          ),
        );

        // ✅ Navigate to login screen (clears back stack)
        Navigator.pushReplacementNamed(context, '/login');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Logout failed: $e'),
            backgroundColor: _danger,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // canPop: true always — we never block the back button here.
      // If a real route is on the stack (e.g. HrDepartmentScreen →
      // SopManagerScreen), Navigator handles it before this PopScope
      // even fires. We only intercept when there is NOTHING left to pop
      // (i.e. we are at the root of the stack) and the user is on a
      // non-Home tab or the sidebar is open.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;

        // Sidebar takes priority — close it before anything else.
        if (_sidebarOpen) {
          closeSidebar();
          return;
        }

        // Dept screens and their sub-pages are all on the same navigator now
        // (no rootNavigator:true). Let that navigator pop naturally.
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
          return;
        }

        // Nothing on the stack — switch to Home tab if not already there.
        if (_currentIndex != 1) {
          setState(() => _currentIndex = 1);
          return;
        }
        // Already on Home tab with nothing to pop → exit the app.
        SystemNavigator.pop();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
        ),
        child: Scaffold(
          backgroundColor: _surface,
          body: Stack(
            children: [
              // Main content
              IndexedStack(
                index: _currentIndex,
                children: [
                  const MySopScreen(),
                  _HomePage(
                    onOpenSidebar: openSidebar,
                    employeeName: _employeeName,
                  ),
                  const _DepartmentsPage(),
                ],
              ),

              // Sidebar overlay
              if (_sidebarOpen)
                AnimatedBuilder(
                  animation: _sidebarFade,
                  builder: (context, child) {
                    return GestureDetector(
                      onTap: closeSidebar,
                      child: Container(
                        color: Colors.black.withOpacity(
                          0.45 * _sidebarFade.value,
                        ),
                      ),
                    );
                  },
                ),

              // Glassmorphic Sidebar
              if (_sidebarOpen)
                AnimatedBuilder(
                  animation: _sidebarSlide,
                  builder: (context, child) {
                    return Transform.translate(
                      offset: Offset(
                        MediaQuery.of(context).size.width *
                            0.78 *
                            _sidebarSlide.value,
                        0,
                      ),
                      child: child,
                    );
                  },
                  child: _GlassSidebar(
                    onClose: closeSidebar,
                    onLogout: _handleLogout,
                  ),
                ),
            ],
          ),
          bottomNavigationBar: _CristaBottomNav(
            currentIndex: _currentIndex,
            onTap: (i) {
              // Pop any pushed routes (dept screens / sub-pages) before
              // switching tab so the dept list always shows fresh.
              final nav = Navigator.of(context);
              while (nav.canPop()) {
                nav.pop();
              }
              setState(() => _currentIndex = i);
            },
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ANIMATED MENU TOGGLE BUTTON
// ─────────────────────────────────────────────────────────────────────────────
class _MenuToggleButton extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onTap;

  static const Color _accent = Color(0xFF3B6FFF);

  const _MenuToggleButton({required this.isOpen, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: isOpen ? _accent : Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color:
                  isOpen
                      ? _accent.withOpacity(0.35)
                      : Colors.black.withOpacity(0.10),
              blurRadius: isOpen ? 16 : 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder:
              (child, anim) => RotationTransition(turns: anim, child: child),
          child: Icon(
            isOpen ? Icons.close_rounded : Icons.menu_rounded,
            key: ValueKey(isOpen),
            color: isOpen ? Colors.white : _accent,
            size: 20,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GLASSMORPHIC SIDEBAR
// ─────────────────────────────────────────────────────────────────────────────
class _GlassSidebar extends StatefulWidget {
  final VoidCallback onClose;
  // ── FIX: Added onLogout callback — navigation happens in the parent widget
  //         so its context is always valid (never unmounted).
  final Future<void> Function() onLogout;

  const _GlassSidebar({required this.onClose, required this.onLogout});

  @override
  State<_GlassSidebar> createState() => _GlassSidebarState();
}

class _GlassSidebarState extends State<_GlassSidebar> {
  final ApiService _apiService = ApiService();
  Map<String, dynamic> _profile = {};
  bool _loadingProfile = true;

  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final profile = await _apiService.getEmployeeProfile();
    if (mounted) {
      setState(() {
        _profile = profile;
        _loadingProfile = false;
      });
    }
  }

  // ── FIX: _logout() now only shows the confirm dialog and delegates the
  //         actual API call + navigation to the parent via widget.onLogout().
  //         This avoids the bug where !mounted returned true after sidebar
  //         was closed, silently killing the logout flow.
  void _showLogoutConfirm() {
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            backgroundColor: Colors.white,
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF1F1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.logout_rounded,
                    color: _danger,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Logout',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ],
            ),
            content: const Text(
              'Are you sure you want to logout from MyNativer?',
              style: TextStyle(color: _inkLight, fontSize: 14),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                style: TextButton.styleFrom(
                  foregroundColor: _inkLight,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Cancel',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx); // close dialog
                  // ── FIX: Delegate to parent — the parent's context stays
                  //         alive after the sidebar is removed from the tree.
                  widget.onLogout();
                },
                style: TextButton.styleFrom(
                  foregroundColor: _danger,
                  backgroundColor: const Color(0xFFFFF1F1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Logout',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
    );
  }

  String _getInitials(String name) {
    if (name.isEmpty) return '?';
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final topPad = MediaQuery.of(context).padding.top;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    final name = (_profile['name'] as String?) ?? '';
    final email = (_profile['email'] as String?) ?? '';
    final designation = (_profile['designation'] as String?) ?? '';

    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: MediaQuery.of(context).size.width * 0.78,
        height: screenHeight,
        child: ClipRRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withOpacity(0.92),
                    const Color(0xFFF0F4FF).withOpacity(0.95),
                  ],
                ),
                border: Border(
                  right: BorderSide(
                    color: const Color(0xFF3B6FFF).withOpacity(0.15),
                    width: 1,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF3B6FFF).withOpacity(0.10),
                    blurRadius: 40,
                    offset: const Offset(8, 0),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // ── Header gradient band ──
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(20, topPad + 20, 20, 28),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // ── Top row: app logo + close button ──
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.water_drop_rounded,
                                    color: Colors.white,
                                    size: 15,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                const Text(
                                  'MyNativer',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 2.5,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            GestureDetector(
                              onTap: widget.onClose,
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.22),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.35),
                                    width: 1,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // ── Centered Avatar ──
                        _loadingProfile
                            ? Container(
                              width: 76,
                              height: 76,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Center(
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation(
                                      Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            )
                            : Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: 76,
                                  height: 76,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withOpacity(0.18),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.55),
                                      width: 2.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.18),
                                        blurRadius: 18,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child:
                                        name.isNotEmpty
                                            ? Text(
                                              _getInitials(name),
                                              style: const TextStyle(
                                                fontSize: 26,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                                letterSpacing: 1,
                                              ),
                                            )
                                            : const Icon(
                                              Icons.person_rounded,
                                              color: Colors.white,
                                              size: 36,
                                            ),
                                  ),
                                ),
                                Positioned(
                                  bottom: 2,
                                  right: 2,
                                  child: Container(
                                    width: 16,
                                    height: 16,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        const SizedBox(height: 14),

                        // ── Name ──
                        _loadingProfile
                            ? _ShimmerLine(width: 140, height: 18)
                            : Text(
                              name.isNotEmpty ? name : 'Employee',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: -0.3,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        const SizedBox(height: 4),

                        // ── Email ──
                        _loadingProfile
                            ? _ShimmerLine(width: 160, height: 13)
                            : (email.isNotEmpty
                                ? Text(
                                  email,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white.withOpacity(0.75),
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                                : const SizedBox.shrink()),
                        const SizedBox(height: 8),

                        // ── Designation badge ──
                        if (!_loadingProfile && designation.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.3),
                              ),
                            ),
                            child: Text(
                              designation,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                                letterSpacing: 0.2,
                              ),
                            ),
                          )
                        else if (_loadingProfile)
                          _ShimmerLine(width: 100, height: 14),
                      ],
                    ),
                  ),

                  const Spacer(),

                  // ── Divider ──
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      height: 1,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            const Color(0xFF3B6FFF).withOpacity(0.2),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── Logout button ──
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPad + 20),
                    child: GestureDetector(
                      onTap: _showLogoutConfirm,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          color: _danger.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _danger.withOpacity(0.25)),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.logout_rounded,
                              color: _danger,
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Logout',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _danger,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PROFILE INFO TILE
// ─────────────────────────────────────────────────────────────────────────────
class _ProfileInfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final Color iconColor;
  final Color iconBg;

  const _ProfileInfoTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.iconColor,
    required this.iconBg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE4E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 15, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF9CA3AF),
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                value == null
                    ? _ShimmerLine(width: 120, height: 12)
                    : Text(
                      value!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF111318),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER LOADING LINE
// ─────────────────────────────────────────────────────────────────────────────
class _ShimmerLine extends StatefulWidget {
  final double width;
  final double height;
  const _ShimmerLine({required this.width, required this.height});

  @override
  State<_ShimmerLine> createState() => _ShimmerLineState();
}

class _ShimmerLineState extends State<_ShimmerLine>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
    _anim = Tween<double>(
      begin: -1,
      end: 2,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder:
          (_, __) => Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              gradient: LinearGradient(
                begin: Alignment(-1 + _anim.value, 0),
                end: Alignment(1 + _anim.value, 0),
                colors: [
                  Colors.white.withOpacity(0.1),
                  Colors.white.withOpacity(0.35),
                  Colors.white.withOpacity(0.1),
                ],
              ),
            ),
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SUPER-MODERN BOTTOM NAVIGATION BAR
// ─────────────────────────────────────────────────────────────────────────────
class _NavItem {
  final IconData icon;
  final String label;
  const _NavItem({required this.icon, required this.label});
}

class _CristaBottomNav extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  const _CristaBottomNav({required this.currentIndex, required this.onTap});
  @override
  State<_CristaBottomNav> createState() => _CristaBottomNavState();
}

class _CristaBottomNavState extends State<_CristaBottomNav>
    with SingleTickerProviderStateMixin {
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _inkLight = Color(0xFF9CA3AF);

  static const _items = [
    _NavItem(icon: Icons.verified_user_outlined, label: 'My SOP'),
    _NavItem(icon: Icons.home_rounded, label: 'Home'),
    _NavItem(icon: Icons.business_outlined, label: 'Dept'),
  ];

  late AnimationController _ctrl;
  late Animation<double> _anim;
  int _prevIndex = 1;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _anim = AlwaysStoppedAnimation(widget.currentIndex.toDouble());
    _prevIndex = widget.currentIndex;
  }

  @override
  void didUpdateWidget(_CristaBottomNav old) {
    super.didUpdateWidget(old);
    if (old.currentIndex != widget.currentIndex) {
      _ctrl.reset();
      _anim = Tween<double>(
        begin: _prevIndex.toDouble(),
        end: widget.currentIndex.toDouble(),
      ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOutCubic));
      _ctrl.forward();
      _prevIndex = widget.currentIndex;
    }
  }

  // In _ShimmerLineState (and any other animated widget)
  @override
  void dispose() {
    _ctrl.stop(); // ← ADD THIS before dispose
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFFFFFFF),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Color(0x143B6FFF),
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      padding: EdgeInsets.only(bottom: bottomPad),
      height: 64 + bottomPad,
      child: Row(
        children: List.generate(3, (i) {
          final isActive = widget.currentIndex == i;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.lightImpact();
                widget.onTap(i);
              },
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 56,
                    height: 32,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeInOut,
                          width: isActive ? 56 : 0,
                          height: 32,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        Icon(
                          _items[i].icon,
                          size: 20,
                          color:
                              isActive
                                  ? const Color(0xFFFFFFFF)
                                  : const Color(0xFF9CA3AF),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 3),
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 250),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                      color:
                          isActive
                              ? const Color(0xFF3B6FFF)
                              : const Color(0xFF9CA3AF),
                    ),
                    child: Text(_items[i].label),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SOP PAGE
// ─────────────────────────────────────────────────────────────────────────────
class _SopPage extends StatelessWidget {
  const _SopPage();

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(context),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: _accentSoft,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Icon(
                        Icons.verified_user_rounded,
                        size: 52,
                        color: _accent,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'SOP',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Standard Operating Procedures',
                      style: TextStyle(fontSize: 14, color: _inkLight),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Coming soon…',
                      style: TextStyle(
                        fontSize: 13,
                        color: _accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return Container(
      height: 68,
      padding: const EdgeInsets.fromLTRB(16, 14, 20, 14),
      decoration: BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_accent, _accentDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.water_drop_rounded,
              color: _white,
              size: 17,
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'MyNativer',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.5,
              color: _accent,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HOME PAGE
// ─────────────────────────────────────────────────────────────────────────────
class _HomePage extends StatefulWidget {
  final VoidCallback onOpenSidebar;
  final String employeeName;
  const _HomePage({required this.onOpenSidebar, required this.employeeName});

  @override
  State<_HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> with TickerProviderStateMixin {
  final ApiService _apiService = ApiService();

  Map<String, dynamic> _revenueData = {};
  bool _isLoadingRevenue = true;

  // ── Yesterday Task Snapshot ──
  Map<String, dynamic> _taskSnapshot = {};
  bool _isLoadingTaskSnapshot = true;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _loadRevenueData();
    _loadTaskSnapshot();
    _fadeController.forward();
    // ── Start session watchdog ──────────────────────────────────────────────
    // Pings the server every 30 s. If another device has logged in and
    // invalidated this session, the redirect to /login happens automatically.
    SessionWatchdog.instance.start(_apiService);
  }

  @override
  void dispose() {
    SessionWatchdog.instance.stop(); // ← stop timer to avoid leaks
    _fadeController.dispose();
    super.dispose();
  }

  Future<void> _loadRevenueData() async {
    if (!mounted) return;
    setState(() => _isLoadingRevenue = true);
    try {
      final response = await _apiService.getRevenueDashboard();
      if (!mounted) return;
      if (response['content']?['error'] == false) {
        final raw = response['content']['data'];
        setState(() {
          _revenueData =
              raw != null ? Map<String, dynamic>.from(raw as Map) : {};
          _isLoadingRevenue = false;
        });
      } else {
        throw Exception(
          response['content']?['message'] ?? 'Failed to load data',
        );
      }
    } catch (e) {
      // SessionExpiredException is handled globally in ApiService (_redirectToLogin).
      // We only need to stop the loading spinner here.
      debugPrint('Error loading revenue: $e');
      if (!mounted) return;
      setState(() => _isLoadingRevenue = false);
    }
  }

  Future<void> _loadTaskSnapshot() async {
    if (!mounted) return;
    setState(() => _isLoadingTaskSnapshot = true);
    try {
      final profile = await _apiService.getEmployeeProfile();
      final employeeId = profile['employee_id'] ?? '';
      if (employeeId.isEmpty) {
        setState(() => _isLoadingTaskSnapshot = false);
        return;
      }
      // Calculate yesterday's date
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final dateStr =
          '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';

      final response = await _apiService.getEmployeeBulkReport(
        employeeId: employeeId,
        fromDate: dateStr,
        toDate: dateStr,
      );
      if (!mounted) return;
      if (response['error'] == false) {
        setState(() {
          _taskSnapshot = Map<String, dynamic>.from(response);
          _isLoadingTaskSnapshot = false;
        });
      } else {
        setState(() => _isLoadingTaskSnapshot = false);
      }
    } catch (e) {
      // SessionExpiredException is handled globally in ApiService (_redirectToLogin).
      debugPrint('Error loading task snapshot: $e');
      if (!mounted) return;
      setState(() => _isLoadingTaskSnapshot = false);
    }
  }

  String _formatCurrency(dynamic amount) {
    double val;
    if (amount == null) {
      val = 0.0;
    } else if (amount is int) {
      val = amount.toDouble();
    } else if (amount is double) {
      val = amount;
    } else {
      val = double.tryParse(amount.toString()) ?? 0.0;
    }
    final decimalStr = val.toStringAsFixed(2);
    final parts = decimalStr.split('.');
    String intPart = parts[0];
    final decPart = parts[1];

    if (intPart.length > 3) {
      final last3 = intPart.substring(intPart.length - 3);
      String rest = intPart.substring(0, intPart.length - 3);
      final buffer = StringBuffer();
      for (int i = 0; i < rest.length; i++) {
        if (i > 0 && (rest.length - i) % 2 == 0) buffer.write(',');
        buffer.write(rest[i]);
      }
      intPart = '${buffer.toString()},$last3';
    }
    return '₹$intPart.$decPart';
  }

  String _formatDate(String dateString) {
    if (dateString.isEmpty) return '';
    try {
      final date = DateTime.parse(dateString);
      return '${date.day} ${_getMonthAbbr(date.month)} ${date.year}';
    } catch (_) {
      return dateString;
    }
  }

  String _getMonthAbbr(int month) {
    const months = [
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
    return months[month - 1];
  }

  @override
  Widget build(BuildContext context) {
    final currentMonth =
        _revenueData['current_month'] != null
            ? Map<String, dynamic>.from(_revenueData['current_month'] as Map)
            : <String, dynamic>{};
    final yesterday =
        _revenueData['yesterday'] != null
            ? Map<String, dynamic>.from(_revenueData['yesterday'] as Map)
            : <String, dynamic>{};

    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Column(
            children: [
              _buildAppBar(),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Yesterday's Task Snapshot ──
                      _buildYesterdayTaskSnapshot(),
                      const SizedBox(height: 24),

                      _buildSectionHeader(
                        'Revenue Summary',
                        Icons.bar_chart_rounded,
                        subtitle:
                            _isLoadingRevenue
                                ? ''
                                : () {
                                  final rawPeriod = currentMonth['period'];
                                  if (rawPeriod == null) return '';
                                  final p = Map<String, dynamic>.from(
                                    rawPeriod as Map,
                                  );
                                  final f = _formatDate(p['from'] ?? '');
                                  final t = _formatDate(p['to'] ?? '');
                                  return (f.isNotEmpty && t.isNotEmpty)
                                      ? '$f – $t'
                                      : '';
                                }(),
                      ),
                      const SizedBox(height: 14),
                      _isLoadingRevenue
                          ? _buildLoadingCard()
                          : _buildRevenueSummaryCard(
                            currentMonth,
                            _revenueData['trajectory'] != null
                                ? Map<String, dynamic>.from(
                                  _revenueData['trajectory'] as Map,
                                )
                                : {},
                          ),
                      const SizedBox(height: 24),

                      _buildSectionHeader(
                        "Yesterday's Revenue",
                        Icons.calendar_today_rounded,
                        subtitle:
                            yesterday['period'] != null
                                ? _formatDate(
                                  Map<String, dynamic>.from(
                                        yesterday['period'] as Map,
                                      )['date'] ??
                                      '',
                                )
                                : '',
                      ),
                      const SizedBox(height: 14),
                      _isLoadingRevenue
                          ? _buildLoadingCard()
                          : _buildYesterdaySection(yesterday),
                      const SizedBox(height: 28),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ────────────────────────────────────────────────────────────────────────────
  // YESTERDAY TASK SNAPSHOT
  // ────────────────────────────────────────────────────────────────────────────
  Widget _buildYesterdayTaskSnapshot() {
    final aggregate =
        _taskSnapshot['aggregate_summary'] != null
            ? Map<String, dynamic>.from(
              _taskSnapshot['aggregate_summary'] as Map,
            )
            : <String, dynamic>{};
    final dateRange =
        _taskSnapshot['date_range'] != null
            ? Map<String, dynamic>.from(_taskSnapshot['date_range'] as Map)
            : <String, dynamic>{};

    final totalTasks = (aggregate['total_tasks'] as num?)?.toInt() ?? 0;
    final sopTasks = (aggregate['total_sop_tasks'] as num?)?.toInt() ?? 0;
    final approvedTasks =
        (aggregate['total_approved_tasks'] as num?)?.toInt() ?? 0;
    final missedSop =
        (aggregate['total_missed_sop_tasks'] as num?)?.toInt() ?? 0;
    final workedDuration =
        aggregate['total_worked_duration']?.toString() ?? '--';
    final unreportedDuration =
        aggregate['total_unreported_duration']?.toString() ?? '--';
    final approvalRate =
        (aggregate['approval_rate_pct'] as num?)?.toDouble() ?? 0.0;
    final avgScore =
        (aggregate['avg_approved_score'] as num?)?.toDouble() ?? 0.0;

    Color scoreColor;
    if (avgScore >= 85) {
      scoreColor = _success;
    } else if (avgScore >= 60) {
      scoreColor = _warning;
    } else {
      scoreColor = _danger;
    }

    String motivTag;
    if (avgScore >= 90) {
      motivTag = '🔥 Excellent yesterday! Beat it today!';
    } else if (avgScore >= 75) {
      motivTag = '💪 Good work! Push harder today!';
    } else if (avgScore >= 50) {
      motivTag = '📈 Room to grow — make today count!';
    } else {
      motivTag = '🚀 New day, new chance — go all out!';
    }

    String dateLabel = '';
    if (dateRange['from_date'] != null) {
      dateLabel = _formatDate(dateRange['from_date'] as String);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.history_rounded,
                size: 16,
                color: Color(0xFFF59E0B),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Yesterday's Performance",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (dateLabel.isNotEmpty)
                    Text(
                      dateLabel,
                      style: const TextStyle(fontSize: 11.5, color: _inkLight),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _isLoadingTaskSnapshot
            ? _buildSnapshotSkeleton()
            : _taskSnapshot.isEmpty
            ? _buildSnapshotEmpty()
            : _buildSnapshotContent(
              totalTasks: totalTasks,
              sopTasks: sopTasks,
              approvedTasks: approvedTasks,
              missedSop: missedSop,
              workedDuration: workedDuration,
              unreportedDuration: unreportedDuration,
              approvalRate: approvalRate,
              avgScore: avgScore,
              scoreColor: scoreColor,
              motivTag: motivTag,
            ),
      ],
    );
  }

  Widget _buildSnapshotContent({
    required int totalTasks,
    required int sopTasks,
    required int approvedTasks,
    required int missedSop,
    required String workedDuration,
    required String unreportedDuration,
    required double approvalRate,
    required double avgScore,
    required Color scoreColor,
    required String motivTag,
  }) {
    final nonSopTasks = totalTasks - sopTasks;
    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top gradient header with score arc ──
          Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  scoreColor.withOpacity(0.92),
                  scoreColor.withOpacity(0.70),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Score arc gauge
                SizedBox(
                  width: 80,
                  height: 80,
                  child: CustomPaint(
                    painter: _ScoreArcPainter(
                      score: avgScore,
                      color: Colors.white,
                      bgColor: Colors.white.withOpacity(0.22),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            avgScore.toStringAsFixed(0),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.1,
                            ),
                          ),
                          const Text(
                            'Score',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        motivTag,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Approval rate mini-bar
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: approvalRate / 100,
                                minHeight: 6,
                                backgroundColor: Colors.white.withOpacity(0.3),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${approvalRate.toStringAsFixed(0)}%',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$workedDuration worked  •  $totalTasks tasks',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: Colors.white.withOpacity(0.82),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── 4 stat chips ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Row(
              children: [
                _snapChip(
                  label: 'Approved',
                  value: '$approvedTasks/$totalTasks',
                  color: _success,
                  icon: Icons.check_circle_outline_rounded,
                ),
                const SizedBox(width: 8),
                _snapChip(
                  label: 'SOP',
                  value: sopTasks.toString(),
                  color: _accent,
                  icon: Icons.verified_outlined,
                ),
                const SizedBox(width: 8),
                _snapChip(
                  label: 'Missed',
                  value: missedSop.toString(),
                  color: missedSop > 0 ? _danger : _success,
                  icon: Icons.error_outline_rounded,
                ),
                const SizedBox(width: 8),
                _snapChip(
                  label: 'Gap',
                  value: unreportedDuration,
                  color: _warning,
                  icon: Icons.timer_off_outlined,
                ),
              ],
            ),
          ),

          // ── Task composition bar chart ──
          if (totalTasks > 0) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Task Composition',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _inkLight,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Stacked bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 10,
                      child: Row(
                        children: [
                          Flexible(
                            flex: sopTasks,
                            child: Container(color: _accent),
                          ),
                          Flexible(
                            flex: nonSopTasks > 0 ? nonSopTasks : 0,
                            child: Container(color: const Color(0xFF10B981)),
                          ),
                          if (missedSop > 0)
                            Flexible(
                              flex: missedSop,
                              child: Container(color: _danger),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Legend
                  Row(
                    children: [
                      _chartLegend('SOP', _accent, sopTasks),
                      const SizedBox(width: 12),
                      _chartLegend(
                        'Non-SOP',
                        const Color(0xFF10B981),
                        nonSopTasks,
                      ),
                      if (missedSop > 0) ...[
                        const SizedBox(width: 12),
                        _chartLegend('Missed', _danger, missedSop),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
        ],
      ),
    );
  }

  Widget _chartLegend(String label, Color color, int count) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '$label ($count)',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _snapChip({
    required String label,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(height: 3),
            Text(
              value,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9.5,
                color: _inkLight,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSnapshotSkeleton() {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(_accent),
          ),
        ),
      ),
    );
  }

  Widget _buildSnapshotEmpty() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: _inkLight),
          SizedBox(width: 10),
          Text(
            'No tasks reported yesterday.',
            style: TextStyle(fontSize: 13, color: _inkLight),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar() {
    final name = widget.employeeName;
    final initials = _getInitials(name);
    return Container(
      height: 68,
      padding: const EdgeInsets.fromLTRB(16, 14, 20, 14),
      decoration: BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: widget.onOpenSidebar,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [_accent, _accentDeep],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _accent.withOpacity(0.30),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  initials,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            'MyNativer',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.5,
              color: _accent,
            ),
          ),
          const Spacer(),
          _LiveDateTime(),
        ],
      ),
    );
  }

  String _getInitials(String name) {
    if (name.isEmpty) return '?';
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  Widget _buildSectionHeader(
    String title,
    IconData icon, {
    String subtitle = '',
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 16, color: _accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                  letterSpacing: -0.2,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11.5, color: _inkLight),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingCard() {
    return Container(
      height: 210,
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _border),
      ),
      child: const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(_accent),
          ),
        ),
      ),
    );
  }

  Widget _buildRevenueSummaryCard(
    Map<String, dynamic> currentMonth,
    Map<String, dynamic> trajectory,
  ) {
    Map<String, dynamic> sub(String key) =>
        currentMonth[key] != null
            ? Map<String, dynamic>.from(currentMonth[key] as Map)
            : {};
    final totalRevenue = (sub('total')['revenue'] as num?)?.toDouble() ?? 0.0;
    final milkRevenue = (sub('milk')['revenue'] as num?)?.toDouble() ?? 0.0;
    final nonMilkRevenue =
        (sub('non_milk')['revenue'] as num?)?.toDouble() ?? 0.0;
    final feedRevenue = (sub('feed')['revenue'] as num?)?.toDouble() ?? 0.0;
    final hasData = totalRevenue > 0;

    // ── Trajectory ──
    Map<String, dynamic> trajSub(String key) =>
        trajectory[key] != null
            ? Map<String, dynamic>.from(trajectory[key] as Map)
            : {};
    final trajPeriod =
        trajectory['period'] != null
            ? Map<String, dynamic>.from(trajectory['period'] as Map)
            : <String, dynamic>{};
    final projTotal =
        (trajSub('total')['projected_revenue'] as num?)?.toDouble() ?? 0.0;
    final projMilk =
        (trajSub('milk')['projected_revenue'] as num?)?.toDouble() ?? 0.0;
    final projNonMilk =
        (trajSub('non_milk')['projected_revenue'] as num?)?.toDouble() ?? 0.0;
    final projFeed =
        (trajSub('feed')['projected_revenue'] as num?)?.toDouble() ?? 0.0;
    final daysElapsed = (trajPeriod['days_elapsed'] as num?)?.toInt() ?? 0;
    final daysInMonth = (trajPeriod['days_in_month'] as num?)?.toInt() ?? 30;
    final hasTrajectory = projTotal > 0;

    // Mini donut segments for header accent
    final donutSegments = [
      _DonutSegment('Milk', milkRevenue, _success, Icons.water_drop_rounded),
      _DonutSegment(
        'Non-Milk',
        nonMilkRevenue,
        _warning,
        Icons.shopping_bag_rounded,
      ),
      _DonutSegment('Velon / B2B', feedRevenue, _danger, Icons.grass_rounded),
    ];

    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: _accent.withOpacity(0.07),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Card gradient header ──
          Container(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Mini donut (total breakdown accent)
                SizedBox(
                  width: 64,
                  height: 64,
                  child: CustomPaint(
                    painter: _DonutChartPainter(
                      segments: donutSegments,
                      hasData: hasData,
                      emptyColor: Colors.white.withOpacity(0.25),
                    ),
                    child: Center(
                      child: Text(
                        '₹',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color:
                              hasData
                                  ? Colors.white
                                  : Colors.white.withOpacity(0.4),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                // Total amounts block
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Label + day badge inline
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            'Total Revenue',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withOpacity(0.75),
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (hasTrajectory)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.28),
                                ),
                              ),
                              child: Text(
                                '$daysElapsed/$daysInMonth days',
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      // This month total amount
                      Text(
                        _formatCurrency(totalRevenue),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color:
                              hasData
                                  ? Colors.white
                                  : Colors.white.withOpacity(0.35),
                          letterSpacing: -0.5,
                          height: 1.1,
                        ),
                      ),
                      if (hasTrajectory && projTotal > 0) ...[
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Icon(
                              Icons.trending_up_rounded,
                              size: 12,
                              color: Colors.white.withOpacity(0.7),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatCurrency(projTotal),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withOpacity(0.85),
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'projected',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withOpacity(0.55),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Column headers ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                const SizedBox(width: 32), // icon placeholder
                const SizedBox(width: 10),
                const Expanded(
                  flex: 2,
                  child: Text(
                    'Category',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: _inkLight,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'This Month',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: _accent.withOpacity(0.8),
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                if (hasTrajectory)
                  const Expanded(
                    flex: 3,
                    child: Text(
                      'Projected',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF6C4EFF),
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            height: 1,
            color: _border,
          ),
          const SizedBox(height: 4),

          // ── Milk row ──
          _linearRevenueRow(
            label: 'Milk',
            icon: Icons.water_drop_rounded,
            color: _success,
            accentColor: const Color(0xFF059669),
            actual: milkRevenue,
            projected: hasTrajectory ? projMilk : null,
            daysElapsed: daysElapsed,
            daysInMonth: daysInMonth,
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(height: 1, color: _border.withOpacity(0.6)),
          ),

          // ── Non-Milk row ──
          _linearRevenueRow(
            label: 'Non-Milk',
            icon: Icons.shopping_bag_rounded,
            color: _warning,
            accentColor: const Color(0xFFD97706),
            actual: nonMilkRevenue,
            projected: hasTrajectory ? projNonMilk : null,
            daysElapsed: daysElapsed,
            daysInMonth: daysInMonth,
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(height: 1, color: _border.withOpacity(0.6)),
          ),

          // ── Velon / B2B row ──
          _linearRevenueRow(
            label: 'Velon / B2B',
            icon: Icons.grass_rounded,
            color: _danger,
            accentColor: const Color(0xFFDC2626),
            actual: feedRevenue,
            projected: hasTrajectory ? projFeed : null,
            daysElapsed: daysElapsed,
            daysInMonth: daysInMonth,
          ),

          const SizedBox(height: 6),

          // ── Footer: stacked composition bar ──
          if (hasData) ...[
            Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 1, color: _border),
                  const SizedBox(height: 10),
                  const Text(
                    'Revenue Mix',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: _inkLight,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 8,
                      child: Row(
                        children: [
                          if (milkRevenue > 0)
                            Flexible(
                              flex: milkRevenue.round(),
                              child: Container(color: _success),
                            ),
                          if (nonMilkRevenue > 0)
                            Flexible(
                              flex: nonMilkRevenue.round(),
                              child: Container(color: _warning),
                            ),
                          if (feedRevenue > 0)
                            Flexible(
                              flex: feedRevenue.round(),
                              child: Container(color: _danger),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _mixLegend(
                        'Milk',
                        _success,
                        totalRevenue > 0 ? milkRevenue / totalRevenue : 0,
                      ),
                      const SizedBox(width: 12),
                      _mixLegend(
                        'Non-Milk',
                        _warning,
                        totalRevenue > 0 ? nonMilkRevenue / totalRevenue : 0,
                      ),
                      const SizedBox(width: 12),
                      _mixLegend(
                        'Velon / B2B',
                        _danger,
                        totalRevenue > 0 ? feedRevenue / totalRevenue : 0,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else
            const SizedBox(height: 10),
        ],
      ),
    );
  }

  /// Single linear row: Category | This Month amount | → Projected amount
  Widget _linearRevenueRow({
    required String label,
    required IconData? icon,
    required Color color,
    required Color accentColor,
    required double actual,
    required double? projected,
    required int daysElapsed,
    required int daysInMonth,
    bool isTotal = false,
    List<_DonutSegment>? donutSegments,
    bool hasData = true,
  }) {
    // Pace arrow: compare actual pace vs expected pace
    // expected at this point = projected * (daysElapsed / daysInMonth)
    IconData? paceIcon;
    Color paceColor = color;
    if (projected != null &&
        projected > 0 &&
        daysInMonth > 0 &&
        daysElapsed > 0) {
      final expectedSoFar = projected * (daysElapsed / daysInMonth);
      final ratio = actual / expectedSoFar;
      if (ratio >= 1.05) {
        paceIcon = Icons.arrow_upward_rounded;
        paceColor = _success;
      } else if (ratio < 0.90) {
        paceIcon = Icons.arrow_downward_rounded;
        paceColor = _danger;
      } else {
        paceIcon = Icons.arrow_forward_rounded;
        paceColor = _warning;
      }
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: isTotal ? 14 : 11,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Icon / mini-donut
          if (isTotal && donutSegments != null)
            SizedBox(
              width: 32,
              height: 32,
              child: CustomPaint(
                painter: _DonutChartPainter(
                  segments: donutSegments,
                  hasData: hasData,
                  emptyColor: _border,
                ),
                child: Center(
                  child: Text(
                    '₹',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: hasData ? _accent : _inkLighter,
                    ),
                  ),
                ),
              ),
            )
          else
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withOpacity(0.10),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 15, color: color),
            ),
          const SizedBox(width: 10),

          // Label
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                fontSize: isTotal ? 13 : 11.5,
                fontWeight: isTotal ? FontWeight.w800 : FontWeight.w600,
                color: isTotal ? _ink : _inkLight,
                letterSpacing: -0.1,
              ),
            ),
          ),

          // This Month column
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  _formatCurrency(actual),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isTotal ? 14 : 12,
                    fontWeight: FontWeight.w800,
                    color: actual > 0 ? color : _inkLighter,
                    letterSpacing: -0.3,
                  ),
                ),
                if (!isTotal && projected != null && projected > 0) ...[
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: (actual / projected).clamp(0.0, 1.0),
                      minHeight: 3,
                      backgroundColor: color.withOpacity(0.12),
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Projected column
          if (projected != null) ...[
            // Pace arrow separator
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child:
                  paceIcon != null
                      ? Icon(paceIcon, size: 13, color: paceColor)
                      : const SizedBox(width: 13),
            ),
            Expanded(
              flex: 3,
              child: Text(
                _formatCurrency(projected),
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: isTotal ? 14 : 12,
                  fontWeight: FontWeight.w800,
                  color: const Color(
                    0xFF6C4EFF,
                  ).withOpacity(projected > 0 ? 0.85 : 0.3),
                  letterSpacing: -0.3,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _mixLegend(String label, Color color, double fraction) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '$label ${(fraction * 100).toStringAsFixed(0)}%',
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildYesterdaySection(Map<String, dynamic> yesterday) {
    Map<String, dynamic> sub(String key) =>
        yesterday[key] != null
            ? Map<String, dynamic>.from(yesterday[key] as Map)
            : {};
    final totalRevenue = (sub('total')['revenue'] as num?)?.toDouble() ?? 0.0;
    final milkRevenue = (sub('milk')['revenue'] as num?)?.toDouble() ?? 0.0;
    final nonMilkRevenue =
        (sub('non_milk')['revenue'] as num?)?.toDouble() ?? 0.0;
    final feedRevenue = (sub('feed')['revenue'] as num?)?.toDouble() ?? 0.0;
    final hasData = totalRevenue > 0;

    final bars = [
      _BarItem('Milk', milkRevenue, _success, Icons.water_drop_rounded),
      _BarItem(
        'Non-Milk',
        nonMilkRevenue,
        _warning,
        Icons.shopping_bag_rounded,
      ),
      _BarItem('Velon / B2B', feedRevenue, _danger, Icons.grass_rounded),
    ];
    final maxVal = [
      milkRevenue,
      nonMilkRevenue,
      feedRevenue,
    ].reduce((a, b) => a > b ? a : b);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: _success.withOpacity(0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_success, const Color(0xFF059669)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.calendar_today_rounded,
                  color: _white,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Yesterday's Revenue",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _inkLight,
                      ),
                    ),
                    Text(
                      _formatCurrency(totalRevenue),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: hasData ? _success : _inkLighter,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              if (!hasData)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _warning.withOpacity(0.3)),
                  ),
                  child: const Text(
                    'No data yet',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: _warning,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Container(height: 1, color: _border),
          const SizedBox(height: 14),

          // Horizontal bar chart
          Column(
            children:
                bars.map((bar) {
                  final fraction = (maxVal > 0) ? bar.value / maxVal : 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        // Label + icon
                        SizedBox(
                          width: 68,
                          child: Row(
                            children: [
                              Icon(bar.icon, size: 13, color: bar.color),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  bar.label,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: _inkLight,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Bar
                        Expanded(
                          child: Stack(
                            children: [
                              Container(
                                height: 22,
                                decoration: BoxDecoration(
                                  color: bar.color.withOpacity(0.10),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              FractionallySizedBox(
                                widthFactor: fraction.clamp(0.0, 1.0),
                                child: Container(
                                  height: 22,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        bar.color,
                                        bar.color.withOpacity(0.7),
                                      ],
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Amount
                        SizedBox(
                          width: 68,
                          child: Text(
                            _formatCurrency(bar.value),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: bar.value > 0 ? bar.color : _inkLighter,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildYesterdayCell({
    required String label,
    required dynamic amount,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          Text(
            _formatCurrency(amount),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: _inkLight),
            maxLines: 1,
          ),
        ],
      ),
    );
  }

  Widget _buildYesterdayDivider() {
    return Container(width: 1, height: 48, color: _border);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DATA HELPERS FOR CHARTS
// ─────────────────────────────────────────────────────────────────────────────
class _DonutSegment {
  final String label;
  final double value;
  final Color color;
  final IconData icon;
  const _DonutSegment(this.label, this.value, this.color, this.icon);
}

class _BarItem {
  final String label;
  final double value;
  final Color color;
  final IconData icon;
  const _BarItem(this.label, this.value, this.color, this.icon);
}

// ─────────────────────────────────────────────────────────────────────────────
// SCORE ARC PAINTER — semi-circle gauge for performance score
// ─────────────────────────────────────────────────────────────────────────────
class _ScoreArcPainter extends CustomPainter {
  final double score;
  final Color color;
  final Color bgColor;

  const _ScoreArcPainter({
    required this.score,
    required this.color,
    required this.bgColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 6;
    const strokeWidth = 7.0;
    const startAngle = -2.35619; // ~-135deg in radians
    const sweepFull = 4.71239; // 270deg

    final bgPaint =
        Paint()
          ..color = bgColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round;

    final fgPaint =
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepFull,
      false,
      bgPaint,
    );

    final clampedScore = score.clamp(0.0, 100.0);
    final sweepFg = (clampedScore / 100.0) * sweepFull;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepFg,
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(_ScoreArcPainter old) =>
      old.score != score || old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────────
// DONUT CHART PAINTER — for revenue breakdown
// ─────────────────────────────────────────────────────────────────────────────
class _DonutChartPainter extends CustomPainter {
  final List<_DonutSegment> segments;
  final bool hasData;
  final Color emptyColor;

  const _DonutChartPainter({
    required this.segments,
    required this.hasData,
    required this.emptyColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = (size.width / 2) - 4;
    final strokeWidth = size.width * 0.18;

    if (!hasData) {
      final paint =
          Paint()
            ..color = emptyColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth;
      canvas.drawCircle(center, outerRadius, paint);
      return;
    }

    final total = segments.fold<double>(0, (s, e) => s + e.value);
    if (total <= 0) {
      final paint =
          Paint()
            ..color = emptyColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth;
      canvas.drawCircle(center, outerRadius, paint);
      return;
    }

    double startAngle = -1.5708; // -90 deg
    const gapAngle = 0.06;

    for (final seg in segments) {
      final sweep = (seg.value / total) * (2 * 3.14159265) - gapAngle;
      if (sweep <= 0) continue;
      final paint =
          Paint()
            ..color = seg.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth
            ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: outerRadius),
        startAngle,
        sweep,
        false,
        paint,
      );
      startAngle += sweep + gapAngle;
    }
  }

  @override
  bool shouldRepaint(_DonutChartPainter old) =>
      old.hasData != hasData || old.segments != segments;
}

// ─────────────────────────────────────────────────────────────────────────────
// LIVE DATE-TIME WIDGET (used in Home header)
// ─────────────────────────────────────────────────────────────────────────────
class _LiveDateTime extends StatefulWidget {
  const _LiveDateTime();
  @override
  State<_LiveDateTime> createState() => _LiveDateTimeState();
}

class _LiveDateTimeState extends State<_LiveDateTime> {
  late DateTime _now;
  late final Stream<DateTime> _stream;

  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _stream = Stream.periodic(
      const Duration(seconds: 30),
      (_) => DateTime.now(),
    );
  }

  String _format(DateTime dt) {
    const months = [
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
    final day = dt.day;
    final month = months[dt.month - 1];
    int hour = dt.hour;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'pm' : 'am';
    if (hour > 12) hour -= 12;
    if (hour == 0) hour = 12;
    return '$day $month, $hour:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DateTime>(
      stream: _stream,
      builder: (context, snap) {
        final dt = snap.data ?? _now;
        return Text(
          _format(dt),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _inkLight,
            letterSpacing: 0.1,
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DEPARTMENTS PAGE — reads from DepartmentConfig + ActiveModulesNotifier.
// No hardcoded data here. To add a dept, edit department_config.dart only.
// ─────────────────────────────────────────────────────────────────────────────
class _DepartmentsPage extends StatefulWidget {
  const _DepartmentsPage();

  @override
  State<_DepartmentsPage> createState() => _DepartmentsPageState();
}

class _DepartmentsPageState extends State<_DepartmentsPage>
    with SingleTickerProviderStateMixin {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _border = Color(0xFFE4E8F0);

  late AnimationController _spinCtrl;

  // Employee data – loaded once, passed to screens that need it
  final ApiService _deptApi = ApiService();
  Map<String, dynamic> _employee = {};

  Future<void> _loadEmployee() async {
    final profile = await _deptApi.getEmployeeProfile();
    if (mounted) setState(() => _employee = profile);
  }

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _loadEmployee();
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    _spinCtrl.repeat();
    await context.read<ActiveModulesNotifier>().refresh();
    _spinCtrl.stop();
    _spinCtrl.reset();
  }

  Future<void> _openDept(BuildContext context, DeptConfig dept) async {
    final notifier = context.read<ActiveModulesNotifier>();

    Widget screen;
    switch (dept.id) {
      case 'hr':
        screen = HrDepartmentScreen(
          activeModules: notifier.modules,
          loading: notifier.loading,
          employee: _employee,
        );
        break;
      case 'crm':
        screen = CrmDepartmentScreen(
          activeModules: notifier.modules,
          loading: notifier.loading,
        );
        break;
      case 'sales':
        screen = SalesDepartmentScreen(
          activeModules: notifier.modules,
          loading: notifier.loading,
        );
        break;
      case 'operations':
        screen = OperationsDepartmentScreen(
          activeModules: notifier.modules,
          loading: notifier.loading,
          employee: _employee,
        );
        break;
      case 'admin':
        screen = AdminDepartmentScreen(
          activeModules: notifier.modules,
          loading: notifier.loading,
          employee: _employee,
        );
        break;
      case 'procurement': // ← ADDED: was missing, so tapping Procurement did nothing
        screen = ProcurementDepartmentScreen(
          activeModules: notifier.modules,
          loading: notifier.loading,
        );
        break;
      default:
        return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    // Watch notifier — rebuilds when modules are refreshed from API.
    final notifier = context.watch<ActiveModulesNotifier>();

    final visibleDepts =
        DepartmentConfig.all
            .where((d) => d.isVisible(notifier.modules))
            .toList();

    return SafeArea(
      child: Column(
        children: [
          // App bar
          Container(
            height: 68,
            padding: const EdgeInsets.fromLTRB(16, 14, 20, 14),
            decoration: BoxDecoration(
              color: _white,
              border: Border(bottom: BorderSide(color: _border, width: 1)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_accent, _accentDeep],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.business_rounded,
                    color: _white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Departments',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: _ink,
                  ),
                ),
                const Spacer(),
                RotationTransition(
                  turns: _spinCtrl,
                  child: IconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    color: _accent,
                    iconSize: 22,
                    tooltip: 'Refresh departments',
                    onPressed: notifier.loading ? null : _handleRefresh,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child:
                notifier.loading
                    ? const Center(child: CircularProgressIndicator())
                    : visibleDepts.isEmpty
                    ? const Center(
                      child: Text(
                        'No departments accessible.',
                        style: TextStyle(color: Color(0xFF6B7280)),
                      ),
                    )
                    : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (int i = 0; i < visibleDepts.length; i++) ...[
                            if (i > 0) const SizedBox(height: 14),
                            _DepartmentCard(
                              icon: visibleDepts[i].icon,
                              label: visibleDepts[i].label,
                              gradientColors: visibleDepts[i].gradientColors,
                              badgeColor: visibleDepts[i].badgeColor,
                              pageCount:
                                  visibleDepts[i]
                                      .visiblePages(notifier.modules)
                                      .length,
                              onTap: () => _openDept(context, visibleDepts[i]),
                            ),
                          ],
                        ],
                      ),
                    ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DEPARTMENT CARD WIDGET
// ─────────────────────────────────────────────────────────────────────────────
class _DepartmentCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<Color> gradientColors;
  final Color badgeColor;
  final int pageCount;
  final VoidCallback onTap;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _border = Color(0xFFE4E8F0);

  const _DepartmentCard({
    required this.icon,
    required this.label,
    required this.gradientColors,
    required this.badgeColor,
    required this.pageCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: gradientColors.first.withOpacity(0.10),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: gradientColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(15),
                boxShadow: [
                  BoxShadow(
                    color: gradientColors.first.withOpacity(0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: _white, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Row(
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$pageCount pages',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              Icons.chevron_right_rounded,
              color: badgeColor.withOpacity(0.6),
              size: 26,
            ),
          ],
        ),
      ),
    );
  }
}
