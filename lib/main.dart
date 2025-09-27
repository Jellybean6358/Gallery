import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';

import 'pages/photos.dart';
import 'pages/search.dart';
import 'pages/settings.dart';
import 'pages/take_photo.dart';
import 'pages/videos.dart';
import 'pages/ai_utilities.dart';
import 'providers/themes.dart';
import 'onboard.dart';

// Global variable to store available cameras
List<CameraDescription> cameras = [];

void main() async {
  // 1. Ensure Flutter binding is initialized first
  WidgetsFlutterBinding.ensureInitialized();

  // 🎯 Edge-to-Edge Implementation: Set system bars to transparent for full screen
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    // Set icons to light since the app's initial view (PhotosScreen) is dark/photo-heavy
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  final prefs = await SharedPreferences.getInstance();
  final themeProvider = ThemeProvider(prefs);
  final bool onboardingComplete = prefs.getBool('onboardingComplete') ?? false;

  try {
    cameras = await availableCameras();
  } on CameraException catch (e) {
    // Log the error without blocking the app
    debugPrint('Error accessing cameras: ${e.code}\nError Message: ${e.description}');
  }

  runApp(
    // 2. Use Provider efficiently for the entire app life
    ChangeNotifierProvider<ThemeProvider>.value(
      value: themeProvider,
      // 3. Use a const constructor where possible
      child: MyApp(),
    ),
  );
}

// 🎯 Optimization: Make MyApp a StatefulWidget to handle global keys and controllers,
// but since the themeProvider and onboardingComplete logic is gone from the constructor,
// we can keep it as a StatelessWidget and access Provider in the build method.
class MyApp extends StatelessWidget {
  // Since themeProvider and onboardingComplete are now accessed via Provider/SharedPreferences
  // within the build context, we can remove them from the constructor and make it const.
  MyApp({super.key});

  // GlobalKey is needed to interact with PhotosScreenState
  final GlobalKey<PhotosScreenState> _photosScreenKey = GlobalKey<PhotosScreenState>();

  // PageController is a class property and does not change, but cannot be const
  final PageController _pageController = PageController(initialPage: 1);

  @override
  Widget build(BuildContext context) {
    // Access the ThemeProvider provided by the parent
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        // We don't need to rebuild the entire MaterialApp if only the theme changes,
        // but MaterialApp manages themes globally, so this is necessary.
        return MaterialApp(
          title: 'Gallery App',
          themeMode: themeProvider.themeMode,
          theme: themeProvider.lightThemeData,
          darkTheme: themeProvider.darkThemeData,
          debugShowCheckedModeBanner: false,

          // 🎯 Optimization: Use const constructors for the static pages
          home: PageView(
            controller: _pageController,
            children: [
              // Use const for stable widgets
              const VideosScreen(),
              _buildHomeScreen(), // Must be rebuilt to access its key
              const GenAIScreen(), // Use const for stable widgets
            ],
          ),
        );
      },
    );
  }

  Widget _buildHomeScreen() {
    return PhotosScreen(
      key: _photosScreenKey,
      openCamera: () async {
        // Ensure context is available and mounted before navigating
        final context = _photosScreenKey.currentContext;
        if (context == null || !context.mounted) return;

        final result = await Navigator.of(context).push(
          MaterialPageRoute(builder: (ctx) => const TakePhotoScreen()),
        );

        // After returning, refresh the list
        if (result == true) {
          _photosScreenKey.currentState?.refreshMediaList();
        }
      },
    );
  }
}

// 🎯 NOTE: Removed SharedPreferences and ThemeProvider from MyApp constructor
// as they are accessed via the context/Provider now.
// Removed onboardingComplete logic as it wasn't used in this widget.
// The initial onboarding check is usually done in a wrapper widget or the home screen itself.