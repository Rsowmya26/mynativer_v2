// lib/screens/login_screen.dart
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import '../utils/app_prefs.dart'; // ✅ ADDED
import '../widgets/google_button.dart'; // web-only Google button (stub on mobile)
import 'home_screen.dart';
import 'dart:convert';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  // =============================================
  // 1. CONTROLLERS & FOCUS NODES
  // =============================================
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _apiService = ApiService();
  final _passwordFocus = FocusNode();

  // ── Google sign-in ──
  // Use the *Web application* OAuth client ID from Google Cloud Console here.
  // The same ID must be listed in GOOGLE_ALLOWED_CLIENT_IDS in staff_login_web.php.
  static const String _googleWebClientId =
      '374453792115-utl99jegb6j05r9p5fn9vtb6e50i2i0i.apps.googleusercontent.com';

  // Android/iOS take the Web ID as serverClientId (so Google issues an
  // idToken for it); Flutter web takes it as clientId. Never both.
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const ['email'],
    clientId: kIsWeb ? _googleWebClientId : null,
    serverClientId: kIsWeb ? null : _googleWebClientId,
    // hostedDomain: 'yourcompany.com', // optional: only allow company accounts
  );
  GoogleSignInAccount? _googleAccount; // the email the user picked
  bool _isGoogleLoading = false;
  StreamSubscription<GoogleSignInAccount?>? _googleSub;

  // =============================================
  // 2. STATE VARIABLES
  // =============================================
  bool _isLoading = false;
  bool _obscurePassword = true;

  // =============================================
  // 3. ANIMATION CONTROLLERS
  // =============================================
  late final AnimationController _entryController;
  late final AnimationController _floatController;
  late final AnimationController _btnPulseController;

  late final Animation<double> _headerFade;
  late final Animation<Offset> _headerSlide;
  late final Animation<double> _lottiFade;
  late final Animation<Offset> _lottiSlide;
  late final Animation<double> _cardFade;
  late final Animation<Offset> _cardSlide;
  late final Animation<double> _floatAnim;
  late final Animation<double> _btnScale;

  // =============================================
  // 4. DESIGN TOKENS
  // =============================================
  static const _white = Color(0xFFFFFFFF);
  static const _ink = Color(0xFF111318);
  static const _inkLight = Color(0xFF6B7280);
  static const _inkLighter = Color(0xFFB0B8C8);
  static const _accent = Color(0xFF3B6FFF);
  static const _accentSoft = Color(0xFFEAEEFF);
  static const _surface = Color(0xFFF2F4FA);
  static const _border = Color(0xFFE4E8F0);
  static const _errorColor = Color(0xFFE53935);

  // =============================================
  // 5. INIT STATE - CHECK AUTO-LOGIN
  // =============================================
  @override
  void initState() {
    super.initState();

    // Animation controllers
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);
    _btnPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);

    // Animation curves
    _headerFade = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    );
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, -0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.0, 0.45, curve: Curves.easeOutCubic),
      ),
    );

    _lottiFade = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.1, 0.5, curve: Curves.easeOut),
    );
    _lottiSlide = Tween<Offset>(
      begin: const Offset(0, 0.15),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.1, 0.5, curve: Curves.easeOutCubic),
      ),
    );

    _cardFade = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.45, 1.0, curve: Curves.easeOut),
    );
    _cardSlide = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.45, 1.0, curve: Curves.easeOutCubic),
      ),
    );

    _floatAnim = Tween<double>(begin: -6, end: 6).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );
    _btnScale = Tween<double>(begin: 1.0, end: 1.015).animate(
      CurvedAnimation(parent: _btnPulseController, curve: Curves.easeInOut),
    );

    _entryController.forward();

    // Flutter web: the Google button reports the chosen account through this
    // stream (signIn() is not used on web).
    if (kIsWeb) {
      _googleSub = _googleSignIn.onCurrentUserChanged.listen((account) {
        if (!mounted) return;
        setState(() => _googleAccount = account);
        if (account != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) FocusScope.of(context).requestFocus(_passwordFocus);
          });
        }
      });
    }

    // ✅ Check for auto-login on app start
    _checkAutoLogin();
  }

  // =============================================
  // 6. AUTO-LOGIN CHECK (UPDATED to use AppPrefs)
  // =============================================
  Future<void> _checkAutoLogin() async {
    // ✅ Use AppPrefs instead of direct SharedPreferences
    final token = await AppPrefs.getBearerToken();
    final isLoggedIn = await AppPrefs.isLoggedIn();

    // If token exists and user is logged in → auto-login!
    if (token != null && token.isNotEmpty && isLoggedIn) {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    }
  }

  // =============================================
  // 7. DISPOSE
  // =============================================
  @override
  void dispose() {
    _googleSub?.cancel();
    _passwordController.dispose();
    _passwordFocus.dispose();
    _entryController.dispose();
    _floatController.dispose();
    _btnPulseController.dispose();
    super.dispose();
  }

  // =============================================
  // 8. LOGIN LOGIC (UPDATED to use AppPrefs)
  // =============================================
  // =============================================
  // 8a. GOOGLE ACCOUNT PICKER
  // =============================================
  Future<void> _pickGoogleAccount() async {
    if (_isGoogleLoading || _isLoading) return;
    setState(() => _isGoogleLoading = true);
    try {
      // signOut first so Google always shows the account chooser
      await _googleSignIn.signOut();
      final account = await _googleSignIn.signIn();
      if (account == null) return; // user closed the chooser
      if (!mounted) return;
      setState(() => _googleAccount = account);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) FocusScope.of(context).requestFocus(_passwordFocus);
      });
    } catch (e) {
      debugPrint('Google sign-in error: $e');
      if (mounted) {
        _showSnack('Google sign-in failed. Please try again.', _errorColor);
      }
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  Future<void> _changeGoogleAccount() async {
    if (_isLoading) return;
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _googleAccount = null;
      _passwordController.clear();
    });
  }

  // =============================================
  // 8b. LOGIN LOGIC
  // =============================================
  Future<void> _handleLogin() async {
    if (_googleAccount == null) {
      _showSnack(
        'Please choose your Google account first',
        Colors.orange.shade700,
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);

    try {
      // Fresh ID token — the server verifies it with Google and checks the
      // email against employee_profile before it looks at the password.
      final googleAuth = await _googleAccount!.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception(
          'Google sign-in expired. Please choose your account again.',
        );
      }

      final response = await _apiService.login(
        email: _googleAccount!.email,
        googleIdToken: idToken,
        password: _passwordController.text,
      );
      final content = response['content'];

      if (content != null && content['error'] == false) {
        // =============================================
        // ✅ Save token and employee data using AppPrefs
        // =============================================
        final bearerToken = content['bearer_token'] ?? '';
        if (bearerToken.isNotEmpty) {
          await AppPrefs.saveBearerToken(bearerToken);
          print('✅ Token saved for auto-login');
        }

        // Save employee data
        final employeeId = content['employee_id'] ?? '';
        final employeeName = content['employee_name'] ?? '';
        final employeeEmail = content['employee_mail_id'] ?? '';
        final designation = content['designation_name'] ?? '';

        if (employeeId.isNotEmpty) {
          await AppPrefs.saveEmployeeData(
            employeeId: employeeId,
            employeeName: employeeName,
            employeeEmail: employeeEmail,
            designation: designation,
          );
        }

        // Save role access
        final roleAccess = content['role_access'] ?? {};
        final activeRoles = content['active_roles'] ?? [];
        await AppPrefs.putString('role_access', jsonEncode(roleAccess));
        await AppPrefs.putString('active_roles', jsonEncode(activeRoles));

        // Save admin flags
        await AppPrefs.putBoolean(
          'is_super_admin',
          roleAccess['super_admin'] == true,
        );
        await AppPrefs.putBoolean('is_admin', roleAccess['admin'] == true);

        await AppPrefs.putBoolean('is_logged_in', true);

        if (mounted) {
          _showSnack('Login successful! Welcome back 🎉', _accent);
          await Future.delayed(const Duration(milliseconds: 500));
          Navigator.pushReplacement(
            context,
            PageRouteBuilder(
              pageBuilder: (_, __, ___) => const HomeScreen(),
              transitionDuration: const Duration(milliseconds: 500),
              transitionsBuilder:
                  (_, anim, __, child) =>
                      FadeTransition(opacity: anim, child: child),
            ),
          );
        }
      } else {
        throw Exception(content?['message'] ?? 'Login failed');
      }
    } catch (e) {
      if (mounted) {
        _showSnack(e.toString().replaceAll('Exception: ', ''), _errorColor);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // =============================================
  // 9. HELPER: SHOW SNACKBAR
  // =============================================
  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // =============================================
  // 10. BUILD METHOD
  // =============================================
  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: _white,
        body: Stack(
          children: [
            _buildBackgroundDecor(),
            SafeArea(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        mq.size.height - mq.padding.top - mq.padding.bottom,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const SizedBox(height: 30),

                        // ① Lottie animation
                        _buildLottie(),

                        const SizedBox(height: 8),

                        // ② App name
                        _buildAppName(),

                        const SizedBox(height: 14),

                        // ③ Tagline
                        _buildTagline(),

                        const SizedBox(height: 32),

                        // ④ Form card (REMOVED Remember Me)
                        _buildFormCard(),

                        const SizedBox(height: 28),

                        // ⑤ Footer
                        _buildFooter(),

                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =============================================
  // 11. BACKGROUND DECORATION
  // =============================================
  Widget _buildBackgroundDecor() {
    return Stack(
      children: [
        Positioned(
          top: -80,
          right: -80,
          child: Container(
            width: 260,
            height: 260,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFEBEFFD),
            ),
          ),
        ),
        Positioned(
          top: 55,
          left: -32,
          child: Container(
            width: 120,
            height: 120,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFF0F4FF),
            ),
          ),
        ),
        Positioned(
          bottom: -100,
          left: -60,
          child: Container(
            width: 300,
            height: 300,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFF5F3FF),
            ),
          ),
        ),
        Positioned(
          top: 130,
          right: 18,
          child: _DotsGrid(
            rows: 4,
            cols: 4,
            spacing: 14,
            color: _accent.withOpacity(0.18),
            dotSize: 3,
          ),
        ),
        Positioned(
          bottom: 110,
          left: 14,
          child: _DotsGrid(
            rows: 3,
            cols: 3,
            spacing: 14,
            color: _accent.withOpacity(0.12),
            dotSize: 3,
          ),
        ),
      ],
    );
  }

  // =============================================
  // 12. LOTTIE ANIMATION
  // =============================================
  Widget _buildLottie() {
    return FadeTransition(
      opacity: _lottiFade,
      child: SlideTransition(
        position: _lottiSlide,
        child: AnimatedBuilder(
          animation: _floatAnim,
          builder:
              (_, child) => Transform.translate(
                offset: Offset(0, _floatAnim.value),
                child: child,
              ),
          child: SizedBox(
            height: 200,
            width: 200,
            child: Lottie.network(
              'https://ni.nativer.in/ac/gamma/crista/assets/login_animation.php',
              repeat: true,
              animate: true,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                return _buildFallbackAnimation();
              },
              frameRate: FrameRate.max,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackAnimation() {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_accent.withOpacity(0.1), _accentSoft],
        ),
      ),
      child: const Icon(Icons.animation_rounded, size: 80, color: _accent),
    );
  }

  // =============================================
  // 13. APP NAME
  // =============================================
  Widget _buildAppName() {
    return FadeTransition(
      opacity: _headerFade,
      child: SlideTransition(
        position: _headerSlide,
        child: Column(
          children: [
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback:
                  (bounds) => const LinearGradient(
                    colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ).createShader(bounds),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'My Nativer',
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 8,
                    height: 1.0,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: 50,
              height: 3,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =============================================
  // 14. TAGLINE
  // =============================================
  Widget _buildTagline() {
    return FadeTransition(
      opacity: _headerFade,
      child: SlideTransition(
        position: _headerSlide,
        child: const Text(
          'Powering a seamless and smarter user experience',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            color: _inkLight,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.3,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  // =============================================
  // 15. FORM CARD (REMOVED Remember Me)
  // =============================================
  Widget _buildFormCard() {
    return FadeTransition(
      opacity: _cardFade,
      child: SlideTransition(
        position: _cardSlide,
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: _border, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 32,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: _accent.withOpacity(0.06),
                blurRadius: 40,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Welcome Back',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Sign in to continue',
                  style: TextStyle(
                    fontSize: 13,
                    color: _inkLight,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 28),

                // Step 1 — choose Google account (email)
                _buildGoogleSection(),

                // Step 2 — password, shown once an account is chosen
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child:
                      _googleAccount == null
                          ? const SizedBox(width: double.infinity)
                          : SizedBox(
                            width: double.infinity,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 16),
                                _buildField(
                                  controller: _passwordController,
                                  label: 'Password',
                                  hint: 'Enter your password',
                                  icon: Icons.lock_outline_rounded,
                                  obscureText: _obscurePassword,
                                  focusNode: _passwordFocus,
                                  textInputAction: TextInputAction.done,
                                  onFieldSubmitted: _handleLogin,
                                  suffixWidget: GestureDetector(
                                    onTap:
                                        () => setState(
                                          () =>
                                              _obscurePassword =
                                                  !_obscurePassword,
                                        ),
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 14),
                                      child: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        color: _inkLighter,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                  validator: (v) {
                                    if (v == null || v.isEmpty) {
                                      return 'Password required';
                                    }
                                    if (v.length < 6) {
                                      return 'Minimum 6 characters';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 20),
                                Row(
                                  children: [
                                    const Spacer(),
                                    GestureDetector(
                                      onTap:
                                          () => _showSnack(
                                            'Contact your admin to reset password',
                                            Colors.orange.shade700,
                                          ),
                                      child: const Text(
                                        'Forgot Password?',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: _accent,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                ),

                const SizedBox(height: 28),

                // Sign In button
                _buildSignInButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =============================================
  // 15b. GOOGLE ACCOUNT SECTION
  // =============================================
  Widget _buildGoogleSection() {
    final account = _googleAccount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Email',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _ink,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child:
              account == null
                  ? _buildGoogleButton()
                  : _buildSelectedAccountTile(account),
        ),
      ],
    );
  }

  Widget _buildGoogleButton() {
    // Flutter web: Google's own rendered button (required on web)
    if (kIsWeb) {
      return SizedBox(
        key: const ValueKey('google_button_web'),
        width: double.infinity,
        height: 54,
        child: Center(child: buildGoogleWebButton()),
      );
    }

    return GestureDetector(
      key: const ValueKey('google_button'),
      onTap: _isGoogleLoading ? null : _pickGoogleAccount,
      child: Container(
        width: double.infinity,
        height: 54,
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border, width: 1),
        ),
        child: Center(
          child:
              _isGoogleLoading
                  ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(_accent),
                    ),
                  )
                  : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _white,
                          shape: BoxShape.circle,
                          border: Border.all(color: _border),
                        ),
                        // Swap for the official Google "G" asset if you have one
                        child: const Text(
                          'G',
                          style: TextStyle(
                            color: Color(0xFF4285F4),
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            height: 1.1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Continue with Google',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
        ),
      ),
    );
  }

  Widget _buildSelectedAccountTile(GoogleSignInAccount account) {
    final name = (account.displayName ?? '').trim();
    return Container(
      key: const ValueKey('google_selected'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _accentSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _accent.withOpacity(0.35), width: 1),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: _accent,
            backgroundImage:
                account.photoUrl != null
                    ? NetworkImage(account.photoUrl!)
                    : null,
            child:
                account.photoUrl == null
                    ? Text(
                      (name.isNotEmpty ? name : account.email)[0].toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                    : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (name.isNotEmpty)
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                Text(
                  account.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _inkLight,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: _changeGoogleAccount,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                'Change',
                style: TextStyle(
                  color: _accent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =============================================
  // 16. TEXT FIELD BUILDER
  // =============================================
  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    TextInputType keyboardType = TextInputType.text,
    List<TextInputFormatter>? inputFormatters,
    Widget? suffixWidget,
    String? Function(String?)? validator,
    FocusNode? focusNode,
    TextInputAction textInputAction = TextInputAction.next,
    VoidCallback? onFieldSubmitted,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _ink,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          textInputAction: textInputAction,
          onFieldSubmitted: (_) => onFieldSubmitted?.call(),
          obscureText: obscureText,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          validator: validator,
          style: const TextStyle(
            color: _ink,
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
          ),
          cursorColor: _accent,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              color: _inkLighter,
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
            ),
            prefixIcon: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Icon(icon, color: _accent, size: 20),
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 48,
              minHeight: 48,
            ),
            suffixIcon: suffixWidget,
            filled: true,
            fillColor: _surface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _border, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _accent, width: 1.8),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _errorColor, width: 1.2),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _errorColor, width: 1.8),
            ),
            errorStyle: const TextStyle(
              color: _errorColor,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  // =============================================
  // 17. SIGN IN BUTTON
  // =============================================
  Widget _buildSignInButton() {
    return ScaleTransition(
      scale: _isLoading ? const AlwaysStoppedAnimation(1.0) : _btnScale,
      child: GestureDetector(
        onTap: _isLoading ? null : _handleLogin,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: double.infinity,
          height: 54,
          decoration: BoxDecoration(
            gradient:
                _isLoading
                    ? const LinearGradient(
                      colors: [Color(0xFF8BA6FF), Color(0xFFA68FFF)],
                    )
                    : const LinearGradient(
                      colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
            borderRadius: BorderRadius.circular(16),
            boxShadow:
                _isLoading
                    ? []
                    : [
                      BoxShadow(
                        color: _accent.withOpacity(0.38),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ],
          ),
          child: Center(
            child:
                _isLoading
                    ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                    : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Text(
                          'Sign In',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ],
                    ),
          ),
        ),
      ),
    );
  }

  // =============================================
  // 18. FOOTER
  // =============================================
  Widget _buildFooter() {
    return FadeTransition(
      opacity: _cardFade,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Container(height: 0.8, color: _border)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  '© 2026 My Nativer',
                  style: TextStyle(
                    fontSize: 11,
                    color: _inkLighter,
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              Expanded(child: Container(height: 0.8, color: _border)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'All rights reserved.',
            style: TextStyle(
              fontSize: 10.5,
              color: _inkLighter.withOpacity(0.7),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Version 1.0.0',
            style: TextStyle(
              fontSize: 10.5,
              color: _inkLighter,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================
// 19. DOT GRID DECORATION
// =============================================
class _DotsGrid extends StatelessWidget {
  const _DotsGrid({
    required this.rows,
    required this.cols,
    required this.spacing,
    required this.color,
    required this.dotSize,
  });

  final int rows;
  final int cols;
  final double spacing;
  final Color color;
  final double dotSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        rows,
        (r) => Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(
            cols,
            (c) => Container(
              width: dotSize,
              height: dotSize,
              margin: EdgeInsets.all(spacing / 2),
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
