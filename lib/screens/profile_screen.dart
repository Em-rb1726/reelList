import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../services/firestore_service.dart';
import '../services/image_data_service.dart';
import '../theme/app_colors.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.initialPhotoBase64,
    this.onPhotoBase64Changed,
    this.firestoreService,
  });

  final String? initialPhotoBase64;
  final ValueChanged<String>? onPhotoBase64Changed;
  final FirestoreService? firestoreService;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isSigningOut = false;
  bool _isDeletingAccount = false;
  bool _isUpdatingName = false;
  bool _isUploadingAvatar = false;
  String? _photoBase64;
  Uint8List? _photoBytes;
  final ImageDataService _imageDataService = ImageDataService();

  @override
  void initState() {
    super.initState();
    _setPhotoBase64(widget.initialPhotoBase64);
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialPhotoBase64 != widget.initialPhotoBase64) {
      _setPhotoBase64(widget.initialPhotoBase64);
    }
  }

  Future<void> _uploadAvatar(User user) async {
    if (_isUploadingAvatar || _isDeletingAccount || _isSigningOut) return;
    setState(() => _isUploadingAvatar = true);
    try {
      final image = await _imageDataService.pickImage();
      if (!mounted) return;
      if (image == null) return;
      await _imageDataService.saveProfilePhotoBase64(user.uid, image.base64);
      if (!mounted) return;
      setState(() => _setPhotoBase64(image.base64));
      widget.onPhotoBase64Changed?.call(image.base64);
      _showMessage('Profile picture updated.');
    } on ImageDataTooLargeException catch (error) {
      if (!mounted) return;
      _showMessage(error.toString());
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not save profile picture: $error');
    } finally {
      if (mounted) setState(() => _isUploadingAvatar = false);
    }
  }

  void _setPhotoBase64(String? value) {
    _photoBase64 = value?.isNotEmpty == true ? value : null;
    if (_photoBase64 == null) {
      _photoBytes = null;
      return;
    }
    try {
      _photoBytes = base64Decode(_photoBase64!);
    } on FormatException {
      _photoBase64 = null;
      _photoBytes = null;
    }
  }

  Future<void> _editDisplayName(User user) async {
    if (_isDeletingAccount || _isSigningOut) return;
    var name = user.displayName?.trim() ?? '';
    final updatedName = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceLow,
          title: const Text('Update display name'),
          content: TextFormField(
            initialValue: name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Your name'),
            onChanged: (value) {
              name = value;
              setDialogState(() {});
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: name.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, name.trim()),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (updatedName == null || !mounted) return;

    setState(() => _isUpdatingName = true);
    try {
      await user.updateDisplayName(updatedName);
      await user.reload();
      if (!mounted) return;
      setState(() => _isUpdatingName = false);
      _showMessage('Display name updated.');
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() => _isUpdatingName = false);
      _showMessage(
        error.message ??
            'Could not update your display name. Please try again.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isUpdatingName = false);
      _showMessage('Could not update your display name: $error');
    }
  }

  Future<void> _changeAccount() => _signOut();

  Future<void> _confirmLogOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceLow,
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again to continue.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.background,
            ),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _signOut();
  }

  Future<void> _signOut() async {
    if (_isSigningOut || _isDeletingAccount) return;
    setState(() => _isSigningOut = true);
    final navigator = Navigator.of(context, rootNavigator: true);
    try {
      await FirebaseAuth.instance.signOut();
      if (navigator.mounted) {
        navigator.popUntil((route) => route.isFirst);
      }
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() => _isSigningOut = false);
      _showMessage(error.message ?? 'Could not sign out. Please try again.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSigningOut = false);
      _showMessage('Could not sign out: $error');
    }
  }

  Future<void> _confirmDeleteAccount() async {
    if (_isDeletingAccount || _isSigningOut) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceLow,
        title: const Text('Permanently delete account?'),
        content: const Text(
          'Your account, watchlist entries, watch history, and custom images '
          'will be permanently deleted and cannot be recovered.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('Delete Account'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB93845),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showMessage('No signed-in account is available to delete.');
      return;
    }

    setState(() => _isDeletingAccount = true);
    final navigator = Navigator.of(context, rootNavigator: true);
    var userDataDeleted = false;
    try {
      final firestoreService = widget.firestoreService ?? FirestoreService();
      await firestoreService.deleteUserData(user.uid);
      userDataDeleted = true;

      try {
        await user.delete();
      } on FirebaseAuthException catch (error) {
        if (error.code != 'requires-recent-login') rethrow;

        final email = user.email;
        if (email == null || email.isEmpty) {
          throw StateError(
            'This account cannot be reauthenticated with a password.',
          );
        }
        final password = await _requestDeletePassword(email);
        if (password == null) {
          if (mounted) {
            _showMessage(
              'Your saved data was deleted, but account deletion was cancelled.',
            );
          }
          return;
        }

        await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: email, password: password),
        );
        await firestoreService.deleteUserData(user.uid);
        await user.delete();
      }

      if (navigator.mounted) {
        navigator.popUntil((route) => route.isFirst);
      }
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      final detail = error.message ?? error.code;
      _showMessage(
        userDataDeleted
            ? 'Your saved data was deleted, but Firebase could not delete the account: $detail'
            : 'Could not delete the account: $detail',
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        userDataDeleted
            ? 'Your saved data was deleted, but the account could not be deleted: $error'
            : 'Could not delete account data: $error',
      );
    } finally {
      if (mounted) setState(() => _isDeletingAccount = false);
    }
  }

  Future<String?> _requestDeletePassword(String email) {
    var password = '';
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceLow,
          title: const Text('Confirm your password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sign in again as $email to permanently delete your account.',
                style: const TextStyle(color: AppColors.textMuted),
              ),
              const SizedBox(height: 14),
              TextField(
                autofocus: true,
                obscureText: true,
                onChanged: (value) => setDialogState(() => password = value),
                decoration: const InputDecoration(labelText: 'Password'),
                onSubmitted: (_) {
                  if (password.isNotEmpty) {
                    Navigator.pop(context, password);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: password.isEmpty
                  ? null
                  : () => Navigator.pop(context, password),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB93845),
                foregroundColor: Colors.white,
              ),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final displayName = _displayName(user);
    final email = user?.email?.trim() ?? '';
    final joined = user?.metadata.creationTime;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          'Profile',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight > 46
                    ? constraints.maxHeight - 46
                    : 0,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSummaryCard(
                        user: user,
                        displayName: displayName,
                        email: email,
                        joined: joined,
                      ),
                      const SizedBox(height: 22),
                      OutlinedButton.icon(
                        onPressed: _isSigningOut || _isDeletingAccount
                            ? null
                            : _changeAccount,
                        icon: const Icon(Icons.switch_account_outlined),
                        label: const Text('Change Account'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                          foregroundColor: AppColors.textPrimary,
                          backgroundColor: AppColors.surface,
                          side: BorderSide(
                            color: AppColors.accent.withValues(alpha: 0.2),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _isSigningOut || _isDeletingAccount
                            ? null
                            : _confirmLogOut,
                        icon: _isSigningOut
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.background,
                                ),
                              )
                            : const Icon(Icons.logout),
                        label: Text(_isSigningOut ? 'Signing Out…' : 'Log Out'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                          backgroundColor: AppColors.accent,
                          foregroundColor: AppColors.background,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: _isDeletingAccount || _isSigningOut
                            ? null
                            : _confirmDeleteAccount,
                        icon: _isDeletingAccount
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFFFF6472),
                                ),
                              )
                            : const Icon(Icons.delete_outline),
                        label: Text(
                          _isDeletingAccount
                              ? 'Deleting Account…'
                              : 'Delete Account',
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          foregroundColor: const Color(0xFFFF6472),
                          backgroundColor: AppColors.surface,
                          side: BorderSide(
                            color: const Color(0xFFFF6472)
                                .withValues(alpha: 0.6),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard({
    required User? user,
    required String displayName,
    required String email,
    required DateTime? joined,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 32),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.055)),
      ),
      child: Column(
        children: [
          GestureDetector(
            onTap: user == null || _isDeletingAccount || _isSigningOut
                ? null
                : () => _uploadAvatar(user),
            child: SizedBox(
              width: 92,
              height: 92,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: const Color(0xFF3A241E),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.55),
                        width: 1.2,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.center,
                    child: _photoBytes == null
                        ? _avatarInitials(user, displayName)
                        : Image.memory(
                            _photoBytes!,
                            width: 84,
                            height: 84,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                _avatarInitials(user, displayName),
                          ),
                  ),
                  Positioned(
                    right: 3,
                    bottom: 3,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.surface, width: 2),
                      ),
                      child: _isUploadingAvatar
                          ? const Padding(
                              padding: EdgeInsets.all(6),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.background,
                              ),
                            )
                          : const Icon(
                              Icons.camera_alt_outlined,
                              color: AppColors.background,
                              size: 15,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (user != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Edit display name',
                  onPressed:
                      _isUpdatingName || _isDeletingAccount || _isSigningOut
                      ? null
                      : () => _editDisplayName(user),
                  visualDensity: VisualDensity.compact,
                  icon: _isUpdatingName
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            color: AppColors.accent,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.edit_outlined,
                          color: AppColors.textMuted,
                          size: 17,
                        ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            email.isEmpty ? 'No email address' : email,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
          ),
          const SizedBox(height: 16),
          Text(
            'Member since ${_formatMemberSince(joined)}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

String _displayName(User? user) {
  final name = user?.displayName?.trim() ?? '';
  if (name.isNotEmpty) return name;
  final email = user?.email?.trim() ?? '';
  if (email.isEmpty) return 'ReelList Member';
  final localPart = email.split('@').first;
  final words = localPart
      .split(RegExp(r'[._+\-]+'))
      .where((word) => word.isNotEmpty)
      .map(
        (word) => '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
      );
  return words.join(' ');
}

String _initials(User? user, String displayName) {
  final name = user?.displayName?.trim() ?? '';
  if (name.isNotEmpty) {
    final parts = name.split(RegExp(r'\s+')).where((part) => part.isNotEmpty);
    return parts.take(2).map((part) => part[0].toUpperCase()).join();
  }
  final localPart = user?.email?.trim().split('@').first ?? '';
  final letters = localPart.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  if (letters.isNotEmpty) {
    return letters.substring(0, letters.length > 1 ? 2 : 1);
  }
  final fallback = displayName.trim();
  return fallback.isEmpty ? '?' : fallback[0].toUpperCase();
}

Widget _avatarInitials(User? user, String displayName) {
  return Text(
    _initials(user, displayName),
    style: const TextStyle(
      color: AppColors.accent,
      fontSize: 24,
      fontWeight: FontWeight.w800,
    ),
  );
}

String _formatMemberSince(DateTime? date) {
  if (date == null) return '—';
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${months[date.month - 1]} ${date.year}';
}
