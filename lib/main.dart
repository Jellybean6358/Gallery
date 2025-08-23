// main.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:camera/camera.dart';

import 'pages/photos.dart';
import 'pages/search.dart';
import 'pages/settings.dart';
import 'pages/take_photo.dart';
import 'pages/videos.dart'; // Import the new videos screen
import 'pages/ai_utilities.dart'; // Import the new AI screen
import 'providers/themes.dart';
import 'onboard.dart';

// Global variable to store available cameras
List<CameraDescription> cameras = [];

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final themeProvider = ThemeProvider(prefs);
  final bool onboardingComplete = prefs.getBool('onboardingComplete') ?? false;

  try {
    cameras = await availableCameras();
  } on CameraException catch (e) {
    debugPrint('Error: ${e.code}\nError Message: ${e.description}');
  }

  runApp(
    MyApp(
      themeProvider: themeProvider,
      onboardingComplete: onboardingComplete,
    ),
  );
}

class MyApp extends StatelessWidget {
  final ThemeProvider themeProvider;
  final bool onboardingComplete;
  MyApp({super.key, required this.themeProvider, required this.onboardingComplete});

  final GlobalKey<PhotosScreenState> _photosScreenKey=GlobalKey<PhotosScreenState>();

  // ✅ FIX: Use a PageController for horizontal swiping
  final PageController _pageController = PageController(initialPage: 1);

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ThemeProvider>.value(
      value: themeProvider,
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) {
          return MaterialApp(
            title: 'Gallery App',
            themeMode: themeProvider.themeMode,
            theme: themeProvider.lightThemeData,
            darkTheme: themeProvider.darkThemeData,
            debugShowCheckedModeBanner: false,
            // ✅ FIX: Use PageView for horizontal navigation
            home: PageView(
              controller: _pageController,
              children: [
                const VideosScreen(), // The screen to the right of Photos
                _buildHomeScreen(), // The main photos screen
                const GenAIScreen(), // The screen to the left of Photos
              ],
            ),
          );
        },
      ),
    );
  }
  Widget _buildHomeScreen() {
    return PhotosScreen(
      key: _photosScreenKey,
      openCamera: () async {
        final result = await Navigator
            .of(_photosScreenKey.currentContext!)
            .push(
          MaterialPageRoute(builder: (context) => const TakePhotoScreen()),
        );
        if (result == true) {
          _photosScreenKey.currentState!.refreshMediaList();
        }
      },
    );
  }
}