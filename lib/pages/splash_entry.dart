import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math';
import 'dart:ui';
import 'package:photo_manager/photo_manager.dart';
import 'dart:typed_data';
import 'package:photo_manager/photo_manager.dart';

// A simple model for the image data needed for the animation
class AnimatedImage {
  final Uint8List data;
  final double orbitRadius;
  final double speed;
  final double startAngle;

  AnimatedImage({required this.data, required this.orbitRadius, required this.speed, required this.startAngle});
}

// 🎯 Key Optimization: Use a StatelessWidget for the main content to allow the
// SplashScreen to fully control the navigation push.
class SplashScreen extends StatefulWidget {
  final Widget nextScreen;

  // A callback to pre-load the necessary data (like the first batch of media)
  final Future<List<AssetEntity>> Function() mediaPreloader;

  const SplashScreen({
    super.key,
    required this.nextScreen,
    required this.mediaPreloader,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late List<AnimatedImage> _animatedImages = [];
  bool _dataLoaded = false;
  bool _animationComplete = false;

  // The final position of the "Photos" title, centered
  Offset? _titleCenter;

  // Store the actual loaded media for the main screen
  List<AssetEntity> _preloadedMedia = [];

  @override
  void initState() {
    super.initState();

    // Set system UI to be light icons on dark background during splash
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
      statusBarColor: Colors.black,
      systemNavigationBarColor: Colors.black,
    ));

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500), // 2.5 seconds for the spiral
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.8, 1.0, curve: Curves.easeOut), // Fade in the final title quickly
      ),
    );

    _loadAndAnimate();
  }

  Future<void> _loadAndAnimate() async {
    // 1. Load Data
    _preloadedMedia = await widget.mediaPreloader();
    await _prepareAnimatedImages(_preloadedMedia.take(6).toList());

    _dataLoaded = true;
    _controller.forward().whenComplete(() {
      setState(() {
        _animationComplete = true;
      });
      // 3. Transition to the main screen
      _navigateToNextScreen();
    });
  }

  Future<void> _prepareAnimatedImages(List<AssetEntity> entities) async {
    final List<AnimatedImage> temp = [];
    final random = Random();

    for (int i = 0; i < entities.length; i++) {
      // Load thumbnail data
      final data = await entities[i].thumbnailDataWithSize(const ThumbnailSize(200, 200));

      if (data != null) {
        temp.add(AnimatedImage(
          data: data,
          // Randomize orbit radius and speed for different paths
          orbitRadius: random.nextDouble() * 150 + 100, // 100 to 250
          speed: random.nextDouble() * 0.5 + 0.3, // 0.3 to 0.8
          startAngle: random.nextDouble() * 2 * pi,
        ));
      }
    }
    setState(() {
      _animatedImages = temp;
    });
  }

  void _navigateToNextScreen() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => widget.nextScreen,
        transitionDuration: const Duration(milliseconds: 500),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          // Fade transition for the main page itself
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Calculate the center point for the title animation end
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_titleCenter == null) {
        final RenderBox renderBox = context.findRenderObject() as RenderBox;
        _titleCenter = renderBox.size.center(Offset.zero);
      }
    });

    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final t = _controller.value; // Animation progress (0.0 to 1.0)

            // This is where the spiral math happens
            final images = _animatedImages.map((image) {
              // Spiral in effect: radius shrinks from orbitRadius to 0
              final currentRadius = image.orbitRadius * (1.0 - t);

              // Angle changes constantly based on speed and time
              final currentAngle = image.startAngle + (t * 2 * pi * image.speed);

              // Size interpolation: start small (0.1), end large (1.0)
              final currentSize = 0.2 + (t * 0.8);

              // Final target position is the center
              final targetX = cos(currentAngle) * currentRadius;
              final targetY = sin(currentAngle) * currentRadius;

              return Transform.translate(
                offset: Offset(targetX, targetY),
                child: Transform.scale(
                  scale: currentSize,
                  child: Opacity(
                    opacity: 1.0 - t, // Fade out as it reaches the center
                    child: ClipOval(
                      child: Image.memory(
                        image.data,
                        width: 50,
                        height: 50,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              );
            }).toList();

            // Photos Title Transition
            final titleScale = t < 0.8 ? 0.0 : _fadeAnimation.value;

            return Stack(
              alignment: Alignment.center,
              children: [
                ...images,
                if (_dataLoaded)
                  Transform.scale(
                    scale: titleScale,
                    child: Text(
                      "Photos",
                      style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  )
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
    ));
    super.dispose();
  }
}