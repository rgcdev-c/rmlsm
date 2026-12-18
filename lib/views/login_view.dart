import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/gradebook_models.dart';
import '../state/app_state.dart';
import '../services/supabase_service.dart';

class LoginView extends StatefulWidget {
  final AppStateController state;

  const LoginView({Key? key, required this.state}) : super(key: key);

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  static const _crimson = Color(0xFF9E0B0F);
  static const _crimsonSoft = Color(0xFFFEF2F2);
  static const _onCrimsonSoft = Color(0xFF7F1D1D);
  static const _bg = Color(0xFFF8FAFC);
  static const _surface = Color(0xFFFFFFFF);
  static const _surfaceSubtle = Color(0xFFF1F5F9);
  static const _onSurface = Color(0xFF0F172A);
  static const _muted = Color(0xFF475569);
  static const _subtle = Color(0xFF627188);
  static const _border = Color(0xFFE2E8F0);

  bool _isLoading = false;
  bool _showProfileForm = false;
  String _userEmail = '';

  final _formKey = GlobalKey<FormState>();
  final _studentIdController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _middleInitialController = TextEditingController();
  final _schedIdController = TextEditingController();
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _checkInitialAuth();

    final db = SupabaseService.instance;
    if (db.isConfigured) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
        final user = data.session?.user;
        if (user != null) {
          await _handleAuthenticatedUser(user);
        }
      });
    }
  }

  Future<void> _handleAuthenticatedUser(User user) async {
    final email = user.email;
    if (email == null || email.isEmpty) return;
    if (mounted) setState(() => _isLoading = true);
    try {
      if (email.toLowerCase() == kSuperAdminEmail) {
        final meta = user.userMetadata ?? const <String, dynamic>{};
        await widget.state.handleTeacherSignIn(
          userId: user.id,
          email: email,
          displayName: (meta['full_name'] ?? meta['name']) as String?,
        );
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final profileExists = await widget.state.handleGoogleSignIn(email);
      if (!mounted) return;
      if (!profileExists) {
        final meta = user.userMetadata ?? const <String, dynamic>{};
        final fullName = (meta['full_name'] ?? meta['name'] ?? '').toString().trim();
        final given = (meta['given_name'] ?? '').toString().trim();
        final family = (meta['family_name'] ?? '').toString().trim();
        final resolvedName = fullName.isNotEmpty
            ? fullName
            : ('$given $family').trim().isNotEmpty
                ? ('$given $family').trim()
                : email.split('@').first;
        final parts = Student.normalizeNameParts(
          firstName: given,
          lastName: family,
          fallbackName: resolvedName,
        );
        _firstNameController.text =
            parts.first.isNotEmpty ? parts.first : email.split('@').first;
        _lastNameController.text = parts.last;
        _middleInitialController.text = parts.middle;
        setState(() {
          _showProfileForm = true;
          _userEmail = email;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      debugPrint('[GC_AUTH] Error handling authenticated user: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _checkInitialAuth() async {
    final db = SupabaseService.instance;
    if (db.currentUser != null) {
      await _handleAuthenticatedUser(db.currentUser!);
    }
  }

  Future<void> _triggerGoogleSignIn() async {
    setState(() => _isLoading = true);
    final db = SupabaseService.instance;

    if (!db.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Supabase is not configured yet. Please supply active keys.'),
          backgroundColor: Color(0xFFE11D48),
        ),
      );
      setState(() => _isLoading = false);
      return;
    }
    try {
      final cleanRedirectTo = '${Uri.base.origin}/';
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: cleanRedirectTo,
      );
    } catch (e) {
      debugPrint('Google Sign-In Error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Sign-in trigger error: $e'),
            backgroundColor: const Color(0xFFE11D48),
          ),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _submitProfile() async {
    final schedCode = _schedIdController.text.trim();
    if (schedCode.isNotEmpty && widget.state.sections.isEmpty) {
      setState(() => _isLoading = true);
      await widget.state.refreshAllData(silent: true);
    }
    if (!_formKey.currentState!.validate()) {
      if (mounted && _isLoading) setState(() => _isLoading = false);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final studentId = _studentIdController.text.trim();
      final firstName = _firstNameController.text.trim().isNotEmpty
          ? _firstNameController.text.trim()
          : _userEmail.split('@').first;
      final lastName = _lastNameController.text.trim();
      final middleInitial = _middleInitialController.text.trim();

      await widget.state.registerStudentProfile(
        studentId: studentId,
        firstName: firstName,
        lastName: lastName,
        middleInitial: middleInitial,
        sectionId: '',
        email: _userEmail,
        completeSignIn: schedCode.isEmpty,
      );

      if (schedCode.isNotEmpty) {
        final schedErr = await widget.state.joinSectionByCode(
          schedCode,
          studentIdOverride: studentId,
        );
        if (schedErr != null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(schedErr),
                backgroundColor: const Color(0xFFD97706),
              ),
            );
          }
          return;
        }
        widget.state.completeStudentSignIn();
      }
    } catch (e) {
      debugPrint('Profile registration error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Registration failed: $e'),
            backgroundColor: const Color(0xFFE11D48),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _cancelAndSignOut() async {
    setState(() => _isLoading = true);
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _showProfileForm = false;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _studentIdController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _middleInitialController.dispose();
    _schedIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 560;

    return Scaffold(
      backgroundColor: _bg,
      body: Column(
        children: [
          // Minimal Collegiate Top Bar (70px)
          Container(
            height: 70,
            padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 32),
            decoration: const BoxDecoration(
              color: _surface,
              border: Border(bottom: BorderSide(color: _border)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: _surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: _border),
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/grc_ccs_logo.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CCS LMS',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _onSurface,
                          height: 1.2,
                        ),
                      ),
                      Text(
                        'Global Reciprocal Colleges • College of Computer Studies',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: _muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!compact)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: _surfaceSubtle,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _border),
                    ),
                    child: Text(
                      'AY 2026–2027',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Main Auth & Onboarding Area
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(compact ? 16 : 32),
                child: Container(
                  constraints: BoxConstraints(maxWidth: _showProfileForm ? 500 : 460),
                  padding: EdgeInsets.all(compact ? 24 : 32),
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0A0F172A),
                        blurRadius: 20,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: _isLoading
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(
                                strokeWidth: 2.5,
                                valueColor: AlwaysStoppedAnimation<Color>(_crimson),
                              ),
                              const SizedBox(height: 20),
                              Text(
                                'Signing in to your academic workspace…',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        )
                      : _showProfileForm
                          ? _buildProfileForm()
                          : _buildLoginOptions(),
                ),
              ),
            ),
          ),

          // Minimal Footer
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: const BoxDecoration(
              color: _surface,
              border: Border(top: BorderSide(color: _border)),
            ),
            child: Text(
              'Global Reciprocal Colleges • College of Computer Studies • CCS LMS Academic Portal',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: _subtle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginOptions() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _crimsonSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Sign-In Portal',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _onCrimsonSoft,
                ),
              ),
            ),
            Text(
              'SSO Enabled',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: _subtle,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // GRC CCS Crest + Wordmark
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: _surface,
                shape: BoxShape.circle,
                border: Border.all(color: _border),
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/images/grc_ccs_logo.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CCS LMS',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: _onSurface,
                      letterSpacing: -0.4,
                    ),
                  ),
                  Text(
                    'Global Reciprocal Colleges, College of Computer Studies',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: _muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        Text(
          'Sign in to your academic workspace',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: _onSurface,
            letterSpacing: -0.25,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Access courses, classwork, attendance, and official grade records using your Google account.',
          style: GoogleFonts.inter(
            fontSize: 13.5,
            height: 1.5,
            color: _muted,
          ),
        ),
        const SizedBox(height: 24),

        // Primary Google Sign-In CTA
        ElevatedButton.icon(
          onPressed: _triggerGoogleSignIn,
          icon: Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Text(
              'G',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: _crimson,
              ),
            ),
          ),
          label: Text(
            'Continue with Google',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: _crimson,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Role Access Helper Note
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surfaceSubtle,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.info_outline_rounded, size: 18, color: _crimson),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Faculty accounts are pre-authorized by the Program Head. Students sign in with their Google account and enroll using a 5-digit Subject Sched ID.',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    height: 1.5,
                    color: _muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfileForm() {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _crimsonSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'First-Time Student Setup',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _onCrimsonSoft,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_user_outlined, size: 14, color: Color(0xFF065F46)),
                  const SizedBox(width: 4),
                  Text(
                    'Google Linked',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF065F46),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Complete Student Registration',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: _onSurface,
                        letterSpacing: -0.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Enter your official GRC Student ID to link your student profile.',
                      style: GoogleFonts.inter(fontSize: 13, color: _muted),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _cancelAndSignOut,
                tooltip: 'Cancel & Sign Out',
                icon: const Icon(Icons.close, size: 18, color: _subtle),
              ),
            ],
          ),
          const SizedBox(height: 20),

          _fieldLabel('Student ID'),
          const SizedBox(height: 6),
          TextFormField(
            controller: _studentIdController,
            autofocus: true,
            style: GoogleFonts.jetBrainsMono(fontSize: 13.5, color: _onSurface),
            onFieldSubmitted: (_) => _submitProfile(),
            decoration: _inputDecoration(hintText: 'e.g. 2024-07-00123'),
            validator: (v) => v == null || v.trim().isEmpty ? 'Student ID is required' : null,
          ),
          const SizedBox(height: 14),

          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('Last Name'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _lastNameController,
                      style: GoogleFonts.inter(fontSize: 13.5, color: _onSurface),
                      decoration: _inputDecoration(hintText: 'Last name'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('First Name'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _firstNameController,
                      style: GoogleFonts.inter(fontSize: 13.5, color: _onSurface),
                      decoration: _inputDecoration(hintText: 'First name'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 84,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('M.I.'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _middleInitialController,
                      textCapitalization: TextCapitalization.characters,
                      style: GoogleFonts.inter(fontSize: 13.5, color: _onSurface),
                      decoration: _inputDecoration(hintText: 'A.'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _fieldLabel('Email Address'),
              Text(
                'Read-only from Google',
                style: GoogleFonts.inter(fontSize: 11, color: _subtle),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: _surfaceSubtle,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _userEmail,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(fontSize: 13.5, color: _muted),
                  ),
                ),
                const Icon(Icons.lock_outline, size: 16, color: _subtle),
              ],
            ),
          ),
          const SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _fieldLabel('Subject Sched ID'),
              Text(
                'Optional • 5 digits',
                style: GoogleFonts.inter(fontSize: 11, color: _subtle),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _schedIdController,
            style: GoogleFonts.jetBrainsMono(fontSize: 13.5, color: _onSurface),
            onFieldSubmitted: (_) => _submitProfile(),
            decoration: _inputDecoration(hintText: 'e.g. 40192'),
            validator: (v) {
              final code = v?.trim() ?? '';
              if (code.isEmpty) return null;
              return widget.state.resolveJoinSectionCode(code).error;
            },
          ),
          const SizedBox(height: 6),
          Text(
            'Enter your first 5-digit Sched ID to join a class immediately, or skip and add classes later.',
            style: GoogleFonts.inter(fontSize: 12, color: _subtle, height: 1.4),
          ),
          const SizedBox(height: 22),

          ElevatedButton.icon(
            onPressed: _submitProfile,
            icon: const Icon(Icons.check_circle_outline, size: 18),
            label: Text(
              'Complete Registration',
              style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _crimson,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _cancelAndSignOut,
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFE11D48)),
            child: Text(
              'Cancel & Sign Out',
              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldLabel(String label) {
    return Text(
      label,
      style: GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: _onSurface,
      ),
    );
  }

  InputDecoration _inputDecoration({required String hintText}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.inter(fontSize: 13, color: _subtle),
      filled: true,
      fillColor: _bg,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _crimson, width: 1.5),
      ),
    );
  }
}
