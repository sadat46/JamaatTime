import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_version.dart';
import '../l10n/app_localizations.dart';
import '../services/app_update_manifest.dart';
import '../services/app_update_service.dart';
import '../services/auth_service.dart';
import '../services/bookmark_service.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/profile/profile_logged_in_content.dart';
import 'admin_tools_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const Color _brandGreen = Color(0xFF388E3C);
  static const double _cardRadius = 18;

  final AuthService _authService = AuthService();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final ScrollController _authScrollController = ScrollController();

  String? _error;
  bool _loading = false;
  bool _showRegister = false;
  bool _isAdmin = false;
  bool _isSuperAdmin = false;
  bool _adminChecked = false;
  bool _passwordVisible = false;
  bool _confirmPasswordVisible = false;
  String _version = '';
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    _checkAdmin();
    _loadVersion();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _authScrollController.dispose();
    super.dispose();
  }

  Future<void> _checkAdmin() async {
    try {
      final role = await _authService.getUserRole();
      if (!mounted) return;

      setState(() {
        _isSuperAdmin = role == UserRole.superadmin;
        _isAdmin = role == UserRole.admin || role == UserRole.superadmin;
        _adminChecked = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSuperAdmin = false;
        _isAdmin = false;
        _adminChecked = true;
      });
    }
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _version = AppVersion.label(
          version: info.version,
          buildNumber: info.buildNumber,
        );
      });
    } catch (_) {
      // Keep version empty if package info is unavailable.
    }
  }

  Future<void> _checkForUpdate() async {
    if (_isChecking) return;
    final updater = AppUpdateService.instance;
    if (!updater.isSupported) {
      await _openDownloadPage();
      return;
    }

    setState(() => _isChecking = true);
    final result = await updater.checkForUpdate();
    if (!mounted) return;
    setState(() => _isChecking = false);

    final strings = AppLocalizations.of(context);
    switch (result) {
      case AppUpdateAvailable(:final manifest):
        await AppUpdateDialog.show(context, manifest);
      case AppUpdateUpToDate():
        _showUpdateSnackBar(strings.appUpdateUpToDate);
      case AppUpdateIncompatible():
        _showUpdateSnackBar(strings.appUpdateIncompatible);
      case AppUpdateCheckFailed(:final reason):
        debugPrint('ProfileScreen: Update check failed - $reason');
        _showUpdateSnackBar(
          strings.appUpdateCheckFailed,
          action: SnackBarAction(
            label: strings.appUpdateOpenDownloadPage,
            onPressed: _openDownloadPage,
          ),
        );
    }
  }

  Future<void> _openDownloadPage() async {
    try {
      await launchUrl(
        AppUpdateManifest.latestReleasePageUri,
        mode: LaunchMode.externalApplication,
      );
    } catch (error) {
      debugPrint('ProfileScreen: Launch failed - $error');
    }
  }

  void _showUpdateSnackBar(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), action: action));
  }

  String _roleLabel() {
    if (_isSuperAdmin) return 'Superadmin';
    if (_isAdmin) return 'Admin';
    return 'User';
  }

  Color _roleColor() {
    if (_isSuperAdmin) return Colors.red;
    if (_isAdmin) return Colors.orange;
    return const Color(0xFF2E7D32);
  }

  Future<void> _handleLogout() async {
    await _authService.signOut();
    if (!mounted) return;
    setState(() {
      _isAdmin = false;
      _isSuperAdmin = false;
      _adminChecked = true;
    });
  }

  String _authFailureMessage(Object error, {required bool isRegistration}) {
    final action = isRegistration ? 'Registration' : 'Login';

    if (error is FirebaseAuthException) {
      final message = switch (error.code) {
        'invalid-email' => 'Enter a valid email address.',
        'user-disabled' => 'This account has been disabled.',
        'user-not-found' => 'No account was found for this email.',
        'wrong-password' ||
        'invalid-credential' => 'The email or password is incorrect.',
        'email-already-in-use' => 'An account already exists for this email.',
        'weak-password' => 'Use a stronger password.',
        'network-request-failed' =>
          'Could not reach Firebase. Check your internet connection.',
        'too-many-requests' => 'Too many attempts. Please wait and try again.',
        'operation-not-allowed' =>
          'Email/password sign-in is not enabled for this Firebase project.',
        'invalid-api-key' =>
          'Firebase is not configured correctly for this platform.',
        'unknown-error' =>
          'Firebase returned an internal error. Check this platform\'s Firebase configuration.',
        _ =>
          error.message?.trim().isNotEmpty == true
              ? error.message!.trim()
              : 'Authentication failed.',
      };

      return '$action failed: $message';
    }

    return '$action failed: $error';
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.grey[700],
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _buildLoggedOutActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 1.8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_cardRadius),
      ),
      child: ListTile(
        minLeadingWidth: 0,
        horizontalTitleGap: 12,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        leading: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _brandGreen.withAlpha(26),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: _brandGreen, size: 20),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          subtitle,
          style: TextStyle(color: Colors.grey[600], fontSize: 12),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Widget _buildLoggedOutSettingsCard() {
    return _buildLoggedOutActionCard(
      icon: Icons.settings,
      title: 'Settings',
      subtitle: 'Prayer calculation, Hijri date, and reminder sound',
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const SettingsScreen()),
        );
      },
    );
  }

  Widget _buildAppInfoCard() {
    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _brandGreen.withAlpha(26),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.info_outline,
                    color: _brandGreen,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'About This App',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _version.isEmpty
                  ? 'Installed version is currently unavailable.'
                  : 'Installed version: $_version',
              style: TextStyle(color: Colors.grey[700], height: 1.3),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isChecking ? null : _checkForUpdate,
                icon: _isChecking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.system_update_alt),
                label: Text(
                  _isChecking
                      ? AppLocalizations.of(context).appUpdateChecking
                      : AppLocalizations.of(context).appUpdateCheck,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _brandGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Copyright (c) 2025 sadat46\nStatic Signal Coy, Savar\nAll rights reserved.',
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.grey[600],
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoggedInContent(User user) {
    if (!_adminChecked) {
      return const Center(child: CircularProgressIndicator());
    }

    return ProfileLoggedInContent(
      email: user.email ?? 'Logged in user',
      roleLabel: _roleLabel(),
      roleColor: _roleColor(),
      isAdmin: _isAdmin,
      isSuperAdmin: _isSuperAdmin,
      onLogout: () {
        _handleLogout();
      },
      onSettingsTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const SettingsScreen()),
        );
      },
      onAdminToolsTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => AdminToolsScreen(
              isAdmin: _isAdmin,
              isSuperAdmin: _isSuperAdmin,
              brandGreen: _brandGreen,
              cardRadius: _cardRadius,
            ),
          ),
        );
      },
      appInfoCard: _buildAppInfoCard(),
      brandGreen: _brandGreen,
      cardRadius: _cardRadius,
    );
  }

  Widget _buildAuthContent(BoxConstraints constraints) {
    return SingleChildScrollView(
      controller: _authScrollController,
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: max(0, constraints.maxHeight - 32),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionLabel('Account Access'),
            Card(
              elevation: 1.5,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(_cardRadius),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _showRegister ? 'Create Account' : 'Sign In',
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Use your email to continue.',
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _emailController,
                      decoration: const InputDecoration(labelText: 'Email'),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _passwordController,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _passwordVisible
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                          onPressed: () {
                            setState(() {
                              _passwordVisible = !_passwordVisible;
                            });
                          },
                        ),
                      ),
                      obscureText: !_passwordVisible,
                    ),
                    if (_showRegister) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _confirmPasswordController,
                        decoration: InputDecoration(
                          labelText: 'Confirm Password',
                          suffixIcon: IconButton(
                            icon: Icon(
                              _confirmPasswordVisible
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                            onPressed: () {
                              setState(() {
                                _confirmPasswordVisible =
                                    !_confirmPasswordVisible;
                              });
                            },
                          ),
                        ),
                        obscureText: !_confirmPasswordVisible,
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (_error != null)
                      Text(_error!, style: const TextStyle(color: Colors.red)),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: _loading
                          ? null
                          : () async {
                              setState(() {
                                _loading = true;
                                _error = null;
                                _adminChecked = false;
                              });
                              try {
                                if (_showRegister) {
                                  if (_passwordController.text !=
                                      _confirmPasswordController.text) {
                                    setState(() {
                                      _error = 'Passwords do not match';
                                      _loading = false;
                                    });
                                    return;
                                  }
                                  await _authService.register(
                                    _emailController.text.trim(),
                                    _passwordController.text.trim(),
                                  );
                                } else {
                                  await _authService.signIn(
                                    _emailController.text.trim(),
                                    _passwordController.text.trim(),
                                  );
                                }

                                await BookmarkService().initialize();
                                await _checkAdmin();
                              } catch (e) {
                                setState(() {
                                  _error = _authFailureMessage(
                                    e,
                                    isRegistration: _showRegister,
                                  );
                                });
                              } finally {
                                if (mounted) {
                                  setState(() {
                                    _loading = false;
                                  });
                                }
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(_showRegister ? 'Create Account' : 'Sign In'),
                    ),
                    TextButton(
                      onPressed: _loading
                          ? null
                          : () {
                              setState(() {
                                _showRegister = !_showRegister;
                                _error = null;
                              });
                            },
                      child: Text(
                        _showRegister
                            ? 'Already have an account? Sign in'
                            : 'Don\'t have an account? Create one',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            _buildSectionLabel('Main Options'),
            _buildLoggedOutSettingsCard(),
            const SizedBox(height: 14),
            _buildSectionLabel('App'),
            _buildAppInfoCard(),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).nav_others),
        centerTitle: true,
        backgroundColor: _brandGreen,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      body: StreamBuilder<User?>(
        stream: _authService.userChanges,
        builder: (context, snapshot) {
          final user = snapshot.data;
          if (user == null) {
            return LayoutBuilder(
              builder: (context, constraints) => _buildAuthContent(constraints),
            );
          }
          return _buildLoggedInContent(user);
        },
      ),
    );
  }
}
