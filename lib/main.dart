/*import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:camera/camera.dart';
import 'pages/photos.dart';
import 'pages/take_photo.dart';
import 'pages/settings.dart';
import 'pages/search.dart';
import 'providers/themes.dart';
import 'onboard.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final themeProvider=ThemeProvider(prefs);
  final bool onboardingcomplete=prefs.getBool('onboardingcomplete')??false;

  try {
    cameras = await availableCameras();
  } on CameraException catch (e) {
    debugPrint('Error: ${e.code}\nError Message: ${e.description}');
  }

  runApp(
    MyApp(
      themeProvider: themeProvider,
      onboardingcomplete: onboardingcomplete,
    )
  );
}
List<CameraDescription> cameras = [];

class MyApp extends StatelessWidget {
  final ThemeProvider themeProvider;
  final bool onboardingcomplete;
  const MyApp({super.key,required this.themeProvider,required this.onboardingcomplete});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ThemeProvider>.value(
      value:themeProvider,
      child:Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        return MaterialApp(
          title: 'Gallery App',
          themeMode: themeProvider.themeMode,
          theme: themeProvider.lightThemeData,
          darkTheme: themeProvider.darkThemeData,
          debugShowCheckedModeBanner: false,
          home: const PhotosScreen(),
          //home: const MainScreen(),
        );
      },
    ),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;
  List<Widget> _widgetOptions = [];

  @override
  void initState() {
    super.initState();
    _widgetOptions = <Widget>[
      const PhotosScreen(),
      const TakePhotoScreen(), // This will directly open camera
      const SettingsScreen(),
    ];
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
      if (index == 1) { // If 'Take a photo' is tapped, navigate to camera directly
        _openCamera();
      }
    });
  }

  Future<void> _openCamera() async {
    // Navigate to the camera screen
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const TakePhotoScreen()),
    );
    // After returning from camera, you might want to refresh the PhotosScreen
    // to show the new photo. This can be done with a callback or provider update.
    if (_selectedIndex != 0) { // If not already on Photos screen, navigate to it
      setState(() {
        _selectedIndex = 0;
      });
    }
    // You might also trigger a refresh of the photos here
    // Provider.of<PhotosProvider>(context, listen: false).refreshPhotos();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: _widgetOptions.elementAt(_selectedIndex),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.miniStartDocked,
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (context) => const SearchScreen()),
          );
        },
        child: const Icon(Icons.search),
      ),
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8.0,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: <Widget>[
            IconButton(
              icon: const Icon(Icons.photo),
              onPressed: () => _onItemTapped(0),
              color: _selectedIndex == 0 ? Theme.of(context).colorScheme.secondary : null,
            ),
            IconButton(
              icon: const Icon(Icons.camera_alt),
              onPressed: () => _onItemTapped(1), // Take a photo
              color: _selectedIndex == 1 ? Theme.of(context).colorScheme.secondary : null,
            ),
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () => _onItemTapped(2),
              color: _selectedIndex == 2 ? Theme.of(context).colorScheme.secondary : null,
            ),
          ],
        ),
      ),
    );
  }
}*/

// main.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'pages/photos.dart';
import 'pages/take_photo.dart';
import 'pages/settings.dart';
import 'pages/search.dart';
import 'providers/themes.dart';
import 'onboard.dart';
import 'package:camera/camera.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final themeProvider = ThemeProvider(prefs);
  final bool onboardingcomplete = prefs.getBool('onboardingComplete') ?? false;

  // Ensure cameras are initialized before running the app
  try {
    cameras = await availableCameras();
  } on CameraException catch (e) {
    debugPrint('Error: ${e.code}\nError Message: ${e.description}');
  }

  runApp(
      MyApp(
        themeProvider: themeProvider,
        onboardingcomplete: onboardingcomplete,
      )
  );
}

// Global variable to store available cameras
List<CameraDescription> cameras = [];

class MyApp extends StatelessWidget {
  final ThemeProvider themeProvider;
  final bool onboardingcomplete;
  const MyApp({super.key, required this.themeProvider, required this.onboardingcomplete});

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
            home: const MainScreen(),
          );
        },
      ),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;
  List<Widget> _widgetOptions = [];
  final GlobalKey<PhotosScreenState> _photosScreenKey = GlobalKey<PhotosScreenState>();

  @override
  void initState() {
    super.initState();
    _widgetOptions = <Widget>[
      // Use a GlobalKey to access the state of PhotosScreen
      PhotosScreen(key: _photosScreenKey),
      //const SettingsScreen(),
    ];
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  Future<void> _openCamera() async {
    final result = await Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const TakePhotoScreen()),
    );
    // After returning from camera, refresh the PhotosScreen
    if (result == true) {
      _photosScreenKey.currentState?.refreshMediaList();
      // Ensure we are on the photos screen after taking a photo
      setState(() {
        _selectedIndex = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true, // This is crucial for the floating navigation bar
      body: Center(
        child: _widgetOptions.elementAt(_selectedIndex),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        onPressed: _openCamera,
        child: const Icon(Icons.camera_alt),
      ),
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 10.0,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: <Widget>[
            IconButton(
              icon: const Icon(Icons.photo),
              onPressed: () => _onItemTapped(0),
              color: _selectedIndex == 0 ? Theme.of(context).colorScheme.secondary : null,
            ),
            const SizedBox(width: 48), // Spacer for the FAB
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () => _onItemTapped(1),
              color: _selectedIndex == 1 ? Theme.of(context).colorScheme.secondary : null,
            ),
          ],
        ),
      ),
    );
  }
}