import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';
import 'screens/auth_screen.dart';
import 'screens/watchlist_shell.dart';
import 'services/notification_service.dart';
import 'theme/app_colors.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await NotificationService.instance.initialize();
  } catch (error, stackTrace) {
    debugPrint('Local notifications initialization failed: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
  runApp(const ReelListApp());
}

class ReelListApp extends StatefulWidget {
  const ReelListApp({super.key});

  @override
  State<ReelListApp> createState() => _ReelListAppState();
}

class _ReelListAppState extends State<ReelListApp> {
  bool _firebaseInitialized = false;
  Object? _initializationError;

  @override
  void initState() {
    super.initState();
    unawaited(_initializeFirebase());
  }

  Future<void> _initializeFirebase() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 15));
      if (mounted) {
        setState(() => _firebaseInitialized = true);
      }
    } catch (error, stackTrace) {
      debugPrint('Firebase initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(() => _initializationError = error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ReelList',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.accent,
          surface: AppColors.surface,
          onSurface: AppColors.textPrimary,
        ),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: _initializationError != null
          ? _FirebaseInitializationError(error: _initializationError)
          : _firebaseInitialized
          ? StreamBuilder<User?>(
              stream: FirebaseAuth.instance.authStateChanges(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _FirebaseInitializationError(error: snapshot.error);
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const _FirebaseInitializing();
                }
                final user = snapshot.data;
                if (user == null) return const AuthScreen();
                return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('users')
                      .doc(user.uid)
                      .snapshots(),
                  builder: (context, profileSnapshot) {
                    final photoBase64 = profileSnapshot.data
                        ?.data()?['photoBase64'];
                    return WatchlistShell(
                      key: ValueKey(user.uid),
                      profilePhotoBase64: photoBase64 is String
                          ? photoBase64
                          : null,
                    );
                  },
                );
              },
            )
          : const _FirebaseInitializing(),
    );
  }
}

class _FirebaseInitializing extends StatelessWidget {
  const _FirebaseInitializing();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.background,
      body: Center(child: CircularProgressIndicator(color: AppColors.accent)),
    );
  }
}

class _FirebaseInitializationError extends StatelessWidget {
  const _FirebaseInitializationError({this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, color: AppColors.accent),
              const SizedBox(height: 12),
              const Text(
                'Could not connect to Firebase.',
                style: TextStyle(color: AppColors.textPrimary),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  '$error',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
