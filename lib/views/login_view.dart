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

  // Profile Form Controllers
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _studentIdController = TextEditingController();
  final _sectionController = TextEditingController();
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    debugPrint('[GC_AUTH] LoginView initState called');
    _checkInitialAuth();

    // Listen for real-time authentication changes (e.g. from Google OAuth deep links)
    final db = SupabaseService.instance;
    debugPrint('[GC_AUTH] db.isConfigured = ${db.isConfigured}');
    if (db.isConfigured) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
        final session = data.session;
        final user = session?.user;
        debugPrint('[GC_AUTH] onAuthStateChange event received: ${data.event}');
        debugPrint('[GC_AUTH] user details: ${user != null ? "${user.email} (id: ${user.id})" : "null"}');
        
        if (user != null && user.email != null) {
          setState(() => _isLoading = true);
          final email = user.email!;
          debugPrint('[GC_AUTH] checking profile for: $email');
          try {
            final profileExists = await widget.state.handleGoogleSignIn(email);
            debugPrint('[GC_AUTH] profileExists result: $profileExists');
            if (!profileExists) {
              setState(() {
                _showProfileForm = true;
                _userEmail = email;
                _isLoading = false;
              });
            } else {
              setState(() => _isLoading = false);
            }
          } catch (e) {
            debugPrint('[GC_AUTH] Error checking profile in listener: $e');
            setState(() => _isLoading = false);
          }
        }
      });
    }
  }

  Future<void> _checkInitialAuth() async {
    final db = SupabaseService.instance;
    debugPrint('[GC_AUTH] _checkInitialAuth called. db.currentUser = ${db.currentUser?.email}');
    if (db.currentUser != null) {
      setState(() => _isLoading = true);
      final email = db.currentUser!.email;
      if (email != null) {
        debugPrint('[GC_AUTH] user found in storage on load: $email');
        try {
          final profileExists = await widget.state.handleGoogleSignIn(email);
          debugPrint('[GC_AUTH] load profileExists result: $profileExists');
          if (!profileExists) {
            setState(() {
              _showProfileForm = true;
              _userEmail = email;
              _isLoading = false;
            });
          }
        } catch (e) {
          debugPrint('[GC_AUTH] Error checking load profile: $e');
          setState(() => _isLoading = false);
        }
      } else {
        setState(() => _isLoading = false);
      }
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
      final cleanRedirectTo = '${Uri.base.scheme}://${Uri.base.host}:${Uri.base.port}/';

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

  Future<void> _triggerSimulatedGoogleSignIn() async {
    final emailController = TextEditingController(text: 'student@gradecraft.edu');
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.psychology, color: Color(0xFF0D9488)),
              const SizedBox(width: 10),
              Text(
                'Sandbox Auth Simulator',
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Simulate a successful Google Sign-in to test the exact Supabase registration and gradebook mapping.',
                style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: emailController,
                decoration: InputDecoration(
                  labelText: 'Simulated Google Email',
                  hintText: 'e.g. student@gradecraft.edu',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: GoogleFonts.inter(color: Colors.red)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                setState(() => _isLoading = true);
                final email = emailController.text.trim();
                if (email.isEmpty) {
                  setState(() => _isLoading = false);
                  return;
                }
                
                final profileExists = await widget.state.handleGoogleSignIn(email);
                if (!profileExists) {
                  setState(() {
                    _showProfileForm = true;
                    _userEmail = email;
                    _isLoading = false;
                  });
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
              ),
              child: Text('Simulate Auth', style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _submitProfile() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill all required fields correctly.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final enteredSection = _sectionController.text.trim().toLowerCase();
      dynamic matchedSection;
      try {
        matchedSection = widget.state.sections.firstWhere(
          (s) => s.name.toLowerCase() == enteredSection || 
                 s.inviteCode.toLowerCase() == enteredSection || 
                 s.id.toLowerCase() == enteredSection
        );
      } catch (_) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Section or Invite Code not found. Please enter a valid section (e.g., 301) or invite code.'),
            backgroundColor: Colors.orange,
          ),
        );
        setState(() => _isLoading = false);
        return;
      }
      final sectionId = matchedSection.id;

      await widget.state.registerStudentProfile(
        studentId: _studentIdController.text.trim(),
        firstName: _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim(),
        sectionId: sectionId,
        email: _userEmail,
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile created successfully! Linking to section gradebook...'),
          backgroundColor: Color(0xFF0D9488),
        ),
      );
    } catch (e) {
      debugPrint('Profile registration error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Registration failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _studentIdController.dispose();
    _sectionController.dispose();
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
                          'Syncing Academic Credentials...',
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
              'GradeCraft',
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
          'Academic Ledger & Workspace Hub',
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
            'Sign In with Google (Real)',
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF0F172A),
            elevation: 1,
            side: const BorderSide(color: Color(0xFFE2E8F0)),
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Simulated Google Sign-In
        OutlinedButton.icon(
          onPressed: _triggerSimulatedGoogleSignIn,
          icon: const Icon(Icons.psychology, color: Color(0xFF0D9488), size: 20),
          label: Text(
            'Simulate Google Sign-in (Demo)',
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF0D9488),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Divider
        Row(
          children: [
            const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'OR ADMIN ACCESS',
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

        // Teacher Command Center bypass
        OutlinedButton.icon(
          onPressed: () => widget.state.bypassAsTeacher(),
          icon: const Icon(Icons.admin_panel_settings_outlined, size: 20),
          label: Text(
            'Bypass to Teacher Dashboard',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF0D9488),
            side: const BorderSide(color: Color(0xFF0D9488)),
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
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
            'Complete Your Profile',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'We registered your Google account ($_userEmail). Please enter your student details to link with your class roster.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF64748B),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 24),

          // First Name Input
          TextFormField(
            controller: _firstNameController,
            style: GoogleFonts.inter(fontSize: 14),
            decoration: InputDecoration(
              labelText: 'First Name',
              labelStyle: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              prefixIcon: const Icon(Icons.person_outline, size: 20),
            ),
            validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
          ),
          const SizedBox(height: 16),

          // Last Name Input
          TextFormField(
            controller: _lastNameController,
            style: GoogleFonts.inter(fontSize: 14),
            decoration: InputDecoration(
              labelText: 'Last Name',
              labelStyle: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              prefixIcon: const Icon(Icons.person_outline, size: 20),
            ),
            validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
          ),
          const SizedBox(height: 16),

          // Student ID Input
          TextFormField(
            controller: _studentIdController,
            style: GoogleFonts.inter(fontSize: 14),
            decoration: InputDecoration(
              labelText: 'Student ID Number',
              labelStyle: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              prefixIcon: const Icon(Icons.badge_outlined, size: 20),
              hintText: 'e.g. 2026-0001',
            ),
            validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
          ),
          const SizedBox(height: 16),

          // Manual Class Section Input
          TextFormField(
            controller: _sectionController,
            style: GoogleFonts.inter(fontSize: 14),
            decoration: InputDecoration(
              labelText: 'Assigned Class Section',
              labelStyle: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              prefixIcon: const Icon(Icons.class_outlined, size: 20),
              hintText: 'e.g., 301, 302, or MATH-201-301',
              helperText: 'Enter your Section Name (e.g., 301) or Invite Code.',
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return 'Required';
              }
              final entered = v.trim().toLowerCase();
              final matches = widget.state.sections.any((s) => 
                s.name.toLowerCase() == entered || 
                s.inviteCode.toLowerCase() == entered || 
                s.id.toLowerCase() == entered
              );
              if (!matches) {
                return 'Invalid Section. Try "301" or "302".';
              }
              return null;
            },
          ),
          const SizedBox(height: 28),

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
              'Save & Load Student Gradebook',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Cancel/Sign out
          TextButton(
            onPressed: () async {
              setState(() => _isLoading = true);
              try {
                await Supabase.instance.client.auth.signOut();
              } catch (_) {}
              setState(() {
                _showProfileForm = false;
                _isLoading = false;
              });
            },
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFE11D48)),
            child: const Text('Cancel & Sign Out'),
          ),
        ],
      ),
    );
  }
}
