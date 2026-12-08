import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../state/app_state.dart';
import '../services/supabase_service.dart';

class LoginView extends StatefulWidget {
  final AppStateController state;

  const LoginView({Key? key, required this.state}) : super(key: key);

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  bool _isLoading = false;
  bool _showProfileForm = false;
  String _userEmail = '';
  String _googleName = '';

  // Admin Email/Password Controllers
  final _teacherEmailController = TextEditingController();
  final _teacherPasswordController = TextEditingController();

  // Student Number Onboarding Controller
  final _formKey = GlobalKey<FormState>();
  final _studentIdController = TextEditingController();
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    debugPrint('[GC_AUTH] LoginView initState called');
    _checkInitialAuth();

    // Listen for real-time authentication changes (e.g. from Google OAuth or email/password)
    final db = SupabaseService.instance;
    debugPrint('[GC_AUTH] db.isConfigured = ${db.isConfigured}');
    if (db.isConfigured) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
        final user = data.session?.user;
        debugPrint('[GC_AUTH] onAuthStateChange event received: ${data.event}');
        if (data.event == AuthChangeEvent.passwordRecovery && user != null) {
          await _showSetNewPasswordDialog(user);
          return;
        }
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
      if (user.appMetadata['provider'] == 'email' ||
          email.toLowerCase() == kSuperAdminEmail) {
        await widget.state.handleTeacherSignIn(
          userId: user.id,
          email: email,
          displayName: user.userMetadata?['name'] as String?,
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
        setState(() {
          _showProfileForm = true;
          _userEmail = email;
          _googleName = resolvedName;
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
    debugPrint('[GC_AUTH] _checkInitialAuth called. db.currentUser = ${db.currentUser?.email}');
    if (db.currentUser != null) {
      await _handleAuthenticatedUser(db.currentUser!);
    }
  }

  Future<void> _submitTeacherAuth() async {
    final email = _teacherEmailController.text.trim();
    final password = _teacherPasswordController.text;

    if (email.isEmpty || password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid email and a password of at least 6 characters.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (!SupabaseService.instance.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Supabase is not configured yet.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sign-in failed: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _sendPasswordReset() async {
    final email = _teacherEmailController.text.trim();
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter your teacher email first.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    if (!SupabaseService.instance.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Supabase is not configured yet.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final redirectTo = '${Uri.base.origin}/';
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: redirectTo,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Password reset link sent to $email. Check your inbox.'),
            backgroundColor: const Color(0xFF0D9488),
          ),
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Reset failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showSetNewPasswordDialog(User user) async {
    if (!mounted) return;
    final controller = TextEditingController();
    String? errorText;
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Set New Password'),
          content: TextField(
            controller: controller,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'New Password (min 6 characters)',
              errorText: errorText,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final pw = controller.text;
                if (pw.length < 6) {
                  setDialogState(() => errorText = 'At least 6 characters required.');
                  return;
                }
                try {
                  await Supabase.instance.client.auth.updateUser(
                    UserAttributes(password: pw),
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on AuthException catch (e) {
                  setDialogState(() => errorText = e.message);
                } catch (e) {
                  setDialogState(() => errorText = 'Update failed: $e');
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
              ),
              child: const Text('Save Password'),
            ),
          ],
        ),
      ),
    );
    Future.delayed(const Duration(milliseconds: 300), controller.dispose);
    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password updated! Signing you in...'),
          backgroundColor: Color(0xFF0D9488),
        ),
      );
      await _handleAuthenticatedUser(user);
    }
  }

  Future<void> _triggerGoogleSignIn() async {
    setState(() => _isLoading = true);
    final db = SupabaseService.instance;

    if (!db.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Supabase is not configured yet. Please supply active keys.'),
          backgroundColor: Colors.red,
        ),
      );
      setState(() => _isLoading = false);
      return;
    }
    try {
      final cleanRedirectTo = '${Uri.base.origin}/';

      // Direct Real Production Google OAuth Trigger
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: cleanRedirectTo,
      );
    } catch (e) {
      debugPrint('Google Sign-In Error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sign-in trigger error: $e'),
          backgroundColor: Colors.red,
        ),
      );
      setState(() => _isLoading = false);
    }
  }

  Future<void> _submitProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final parts = _googleName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
      final firstName = parts.isNotEmpty ? parts.first : _userEmail.split('@').first;
      final lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';

      await widget.state.registerStudentProfile(
        studentId: _studentIdController.text.trim(),
        firstName: firstName,
        lastName: lastName,
        sectionId: '',
        email: _userEmail,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Welcome! Enter your Subject Sched ID to enroll in your classes.'),
            backgroundColor: Color(0xFF0D9488),
          ),
        );
      }
    } catch (e) {
      debugPrint('Profile registration error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Registration failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _teacherEmailController.dispose();
    _teacherPasswordController.dispose();
    _studentIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF0D9488)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 480),
              padding: const EdgeInsets.all(40),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.95),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: _isLoading
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(
                          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0D9488)),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Signing in...',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF475569),
                          ),
                        ),
                      ],
                    )
                  : _showProfileForm
                      ? _buildProfileForm()
                      : _buildLoginOptions(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginOptions() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Brand Title
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0D9488),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.school, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 16),
            Text(
              'CCS LMS',
              style: GoogleFonts.outfit(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF0F172A),
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Simple Gradebook & Class Manager',
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 40),

        // Google Sign-In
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
            child: const Text(
              'G',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Color(0xFF4285F4),
                fontFamily: 'Google Sans',
              ),
            ),
          ),
          label: Text(
            'Continue with Google',
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0D9488),
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'For students, teachers, and program heads — no account sign-up needed.',
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
        ),
        const SizedBox(height: 24),

        // Divider
        Row(
          children: [
            const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'OR ADMIN EMAIL SIGN IN',
                style: GoogleFonts.inter(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF94A3B8),
                  letterSpacing: 1.0,
                ),
              ),
            ),
            const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
          ],
        ),
        const SizedBox(height: 20),

        TextField(
          controller: _teacherEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'Admin / Staff Email',
            hintText: 'admin@grc.edu.ph',
            prefixIcon: const Icon(Icons.email_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _teacherPasswordController,
          obscureText: true,
          onSubmitted: (_) => _submitTeacherAuth(),
          decoration: InputDecoration(
            labelText: 'Password',
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _sendPasswordReset,
            child: Text(
              'Forgot password?',
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF0D9488)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _submitTeacherAuth,
          icon: const Icon(Icons.login, size: 18),
          label: Text(
            'Sign In with Email',
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF0F172A),
            side: const BorderSide(color: Color(0xFFCBD5E1)),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
          Text(
            'Enter Your Student Number',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDFA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF99F6E4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.verified_user_outlined, color: Color(0xFF0D9488), size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _googleName,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        _userEmail,
                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF475569)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Student Number Input
          TextFormField(
            controller: _studentIdController,
            autofocus: true,
            style: GoogleFonts.inter(fontSize: 14),
            onFieldSubmitted: (_) => _submitProfile(),
            decoration: InputDecoration(
              labelText: 'Student Number',
              labelStyle: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              prefixIcon: const Icon(Icons.badge_outlined, size: 20),
              hintText: 'e.g. 2026-0001',
              helperText: 'You will enroll in your subjects using your Subject Sched ID next.',
            ),
            validator: (v) => v == null || v.trim().isEmpty ? 'Student number is required' : null,
          ),
          const SizedBox(height: 24),

          // Submit button
          ElevatedButton(
            onPressed: _submitProfile,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D9488),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Continue to Student Homepage',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Cancel/Sign out
          TextButton(
            onPressed: () async {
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
            },
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFE11D48)),
            child: const Text('Cancel & Sign Out'),
          ),
        ],
      ),
    );
  }
}
