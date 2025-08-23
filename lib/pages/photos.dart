import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'dart:io';
import 'dart:ui';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import '../providers/themes.dart';
import 'search.dart';
import '../pages/take_photo.dart';
import '../pages/photos.dart';

enum GridState { square, original, fun }

// ✅ FIX: The MD3FunClipper class is now correctly placed at the top level.
class MD3FunClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()
      ..moveTo(size.width * 0.1, size.height * 0.3)
      ..quadraticBezierTo(size.width * 0.2, 0, size.width * 0.5, 0)
      ..quadraticBezierTo(size.width * 0.8, 0, size.width * 0.9, size.height * 0.3)
      ..quadraticBezierTo(size.width, size.height * 0.5, size.width * 0.9, size.height * 0.7)
      ..quadraticBezierTo(size.width * 0.8, size.height, size.width * 0.5, size.height)
      ..quadraticBezierTo(size.width * 0.2, size.height, size.width * 0.1, size.height * 0.7)
      ..quadraticBezierTo(0, size.height * 0.5, size.width * 0.1, size.height * 0.3)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}

// ✅ FIX: The _AnimatedGlassButton and its state class are moved to the top level.
class _AnimatedGlassButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onPressed;
  const _AnimatedGlassButton({required this.icon, required this.onPressed});

  @override
  State<_AnimatedGlassButton> createState() => _AnimatedGlassButtonState();
}

class _AnimatedGlassButtonState extends State<_AnimatedGlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.9 : 1.0,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          splashColor: Colors.white.withOpacity(0.2),
          highlightColor: Colors.white.withOpacity(0.1),
          onTap: widget.onPressed,
          onHighlightChanged: (isPressed) {
            setState(() => _pressed = isPressed);
          },
          child: ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  border: Border.all(color: Colors.white.withOpacity(0.25)),
                  shape: BoxShape.circle,
                ),
                child: Icon(widget.icon, color: Colors.white, size: 20),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PhotosScreen extends StatefulWidget {
  final VoidCallback openCamera;
  const PhotosScreen({super.key, required this.openCamera});

  @override
  State<PhotosScreen> createState() => PhotosScreenState();
}

class PhotosScreenState extends State<PhotosScreen> with WidgetsBindingObserver, SingleTickerProviderStateMixin {

  final List<AssetEntity> _mediaList = [];
  int _currentPage = 0;
  int _lastPage = 0;
  bool _isLoading = false;
  final ScrollController _scrollController = ScrollController();
  VideoPlayerController? _videoPlayerController;
  GridState _gridState = GridState.square;

  PermissionStatus _imagesPermissionStatus = PermissionStatus.denied;
  PermissionStatus _videosPermissionStatus = PermissionStatus.denied;


  late final AnimationController _blurController;
  late final Animation<double> _blurAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAndRequestPermissions();
    _scrollController.addListener(() {
      if (_scrollController.position.userScrollDirection == ScrollDirection.reverse) {
        _blurController.forward();
      } else if (_scrollController.position.userScrollDirection == ScrollDirection.forward) {
        if (_scrollController.position.pixels < 10) { // a small threshold to avoid flicker
          _blurController.reverse();
        }
      }
      if (_scrollController.position.pixels == _scrollController.position.maxScrollExtent && !_isLoading) {
        _loadMoreMedia();
      }
    });

    _blurController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _blurAnimation=Tween<double>(begin: 0,end: 15.0).animate(_blurController);

  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    _videoPlayerController?.dispose();
    _blurController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAndRequestPermissions();
    }
  }

  void refreshMediaList() {
    _mediaList.clear();
    _currentPage = 0;
    _lastPage = 0;
    _loadMedia();
  }

  Future<void> _checkAndRequestPermissions() async {
    final PermissionStatus imagesStatus = await Permission.photos.status;
    final PermissionStatus videosStatus = await Permission.videos.status;

    setState(() {
      _imagesPermissionStatus = imagesStatus;
      _videosPermissionStatus = videosStatus;
    });

    if (imagesStatus.isGranted || videosStatus.isGranted) {
      _mediaList.clear();
      _currentPage = 0;
      _lastPage = 0;
      await _loadMedia();
    } else {
      final Map<Permission, PermissionStatus> statuses = await [
        Permission.photos,
        Permission.videos,
      ].request();

      setState(() {
        _imagesPermissionStatus = statuses[Permission.photos] ?? PermissionStatus.denied;
        _videosPermissionStatus = statuses[Permission.videos] ?? PermissionStatus.denied;
      });

      if (_imagesPermissionStatus.isGranted || _videosPermissionStatus.isGranted) {
        refreshMediaList();
      } else {
        debugPrint('Media permissions denied.');
      }
    }
  }

  Future<void> _loadMedia() async {
    if (_imagesPermissionStatus != PermissionStatus.granted && _videosPermissionStatus != PermissionStatus.granted) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final AssetPathEntity? album = await PhotoManager.getAssetPathList(
      type: RequestType.common,
      hasAll: true,
    ).then((list) => list.firstWhere((element) => element.isAll, orElse: () => list.first));

    if (album == null) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    final List<AssetEntity> media = await album.getAssetListPaged(
      page: _currentPage,
      size: 50,
    );

    setState(() {
      _mediaList.addAll(media);
      _isLoading = false;
      if (media.length < 50) {
        _lastPage = _currentPage;
      } else {
        _currentPage++;
      }
    });
  }

  Future<void> _loadMoreMedia() async {
    if (_isLoading || _currentPage > _lastPage || (_imagesPermissionStatus != PermissionStatus.granted && _videosPermissionStatus != PermissionStatus.granted)) return;
    await _loadMedia();
  }

  Future<void> _showMediaFullScreen(AssetEntity entity) async {
    File? mediaFile;

    if (entity.type == AssetType.video) {
      mediaFile = await entity.file;
      if (mediaFile != null) {
        _videoPlayerController = VideoPlayerController.file(mediaFile)
          ..initialize().then((_) {
            if (mounted) setState(() {});
            _videoPlayerController?.play();
          });
      }
    } else if (entity.type == AssetType.image) {
      mediaFile = await entity.file;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          backgroundColor: Colors.black,
          body: Center(
            child: mediaFile != null
                ? (entity.type == AssetType.image
                ? Image.file(
              mediaFile,
              fit: BoxFit.contain,
            )
                : _videoPlayerController != null && _videoPlayerController!.value.isInitialized
                ? AspectRatio(
              aspectRatio: _videoPlayerController!.value.aspectRatio,
              child: VideoPlayer(_videoPlayerController!),
            )
                : const CircularProgressIndicator())
                : const CircularProgressIndicator(),
          ),
          floatingActionButton: entity.type == AssetType.video && _videoPlayerController != null
              ? FloatingActionButton(
            onPressed: () {
              setState(() {
                _videoPlayerController!.value.isPlaying
                    ? _videoPlayerController!.pause()
                    : _videoPlayerController!.play();
              });
            },
            child: Icon(
              _videoPlayerController!.value.isPlaying ? Icons.pause : Icons.play_arrow,
            ),
          )
              : null,
        ),
      ),
    );

    _videoPlayerController?.pause();
    _videoPlayerController?.dispose();
    _videoPlayerController = null;
  }

  void _showSettingsDialog() {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: "Settings",
      transitionBuilder: (context, anim1, anim2, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(anim1),
          child: FadeTransition(
            opacity: anim1,
            child: child,
          ),
        );
      },
      pageBuilder: (context, anim1, anim2) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 32.0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24.0),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
                child: Container(
                  width: double.infinity,
                  height: 250,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    gradient: LinearGradient(
                      colors: [
                        Theme.of(context).colorScheme.primary.withOpacity(0.5),
                        Theme.of(context).colorScheme.secondary.withOpacity(0.5),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24.0),
                    border: Border.all(color: Colors.white.withOpacity(0.4)),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildThemeSwitcher(),
                        const SizedBox(height: 20),
                        ListTile(
                          leading: const Icon(Icons.info_outline, color: Colors.white),
                          title: const Text('About', style: TextStyle(color: Colors.white)),
                          onTap: () {
                            Navigator.pop(context);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildThemeSwitcher() {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        return SwitchListTile(
          title: const Text(
            'Dark Mode',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          secondary: Icon(
            themeProvider.themeMode == ThemeMode.dark ? Icons.dark_mode : Icons.light_mode,
            color: Colors.white,
          ),
          value: themeProvider.themeMode == ThemeMode.dark,
          onChanged: (value) {
            themeProvider.toggleTheme(value);
          },
          activeColor: Colors.teal,
          inactiveThumbColor: Colors.blueGrey,
          activeTrackColor: Colors.teal.shade200,
          inactiveTrackColor: Colors.blueGrey.shade200,
        );
      },
    );
  }

  void _showGenAiNotification() {
    final snackBar = SnackBar(
      content: const Text(
        'AI features coming soon!',
        style: TextStyle(color: Colors.white),
      ),
      backgroundColor: Theme.of(context).colorScheme.primary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10.0),
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(snackBar);
  }

  void _toggleGridState() {
    setState(() {
      switch (_gridState) {
        case GridState.square:
          _gridState = GridState.original;
          break;
        case GridState.original:
          _gridState = GridState.fun;
          break;
        case GridState.fun:
          _gridState = GridState.square;
          break;
      }
    });
  }

  SliverGridDelegate _getGridDelegate() {
    switch (_gridState) {
      case GridState.square:
        return const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 4.0,
          mainAxisSpacing: 4.0,
        );
      case GridState.original:
        return const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 200.0,
          childAspectRatio: 3 / 2,
          crossAxisSpacing: 4.0,
          mainAxisSpacing: 4.0,
        );
      case GridState.fun:
        return const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 4.0,
          mainAxisSpacing: 4.0,
        );
    }
  }

  Widget _buildMediaTile(AssetEntity entity, Uint8List thumbnailData) {
    Widget imageWidget = Image.memory(
      thumbnailData,
      fit: BoxFit.cover,
    );

    if (_gridState == GridState.fun) {
      imageWidget = ClipPath(
        clipper: MD3FunClipper(),
        child: imageWidget,
      );
    } else {
      imageWidget = ClipRRect(
        borderRadius: BorderRadius.circular(8.0),
        child: imageWidget,
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        imageWidget,
        if (entity.type == AssetType.video)
          const Positioned(
            bottom: 4,
            right: 4,
            child: Icon(Icons.play_circle_fill, color: Colors.white),
          ),
      ],
    );
  }

  /*Widget _buildGlassmorphicAppBar(BuildContext context) {
    final safePadding = MediaQuery.of(context).padding.top;

    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        height: kToolbarHeight + safePadding + 20,
        width: double.infinity,
        child: ClipRRect(
          child: AnimatedBuilder(
            animation: _blurAnimation,
            builder: (context, child) {
              return BackdropFilter(
                filter: ImageFilter.blur(sigmaX: _blurAnimation.value, sigmaY: _blurAnimation.value),
                child: Container(
                  color: Colors.black.withOpacity(0.3),
                  // The rest of your app bar content
                  child: child,
                ),
              );
            },
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    height: 30,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color.fromRGBO(0, 0, 0, 0.25),
                          Color.fromRGBO(0, 0, 0, 0.15),
                          Color.fromRGBO(0, 0, 0, 0.07),
                          Color.fromRGBO(0, 0, 0, 0.0),
                        ],
                        stops: [0.0, 0.25, 0.5, 1.0],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: safePadding,
                  left: 0,
                  right: 0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Photos',
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            shadows: [
                              const Shadow(
                                blurRadius: 6.0,
                                color: Colors.black87,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          children: [
                            _buildAnimatedGlassButton(
                              icon: Icons.search,
                              onPressed: () {},
                            ),
                            const SizedBox(width: 10),
                            _buildAnimatedGlassButton(
                              icon: Icons.auto_awesome,
                              onPressed: _showGenAiNotification,
                            ),
                            const SizedBox(width: 10),
                            _buildAnimatedGlassButton(
                              icon: Icons.more_vert,
                              onPressed: _showSettingsDialog,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }*/

  Widget _buildAnimatedGlassButton({
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return _AnimatedGlassButton(
      icon: icon,
      onPressed: onPressed,
    );
  }

  Widget _buildGlassmorphicBottomActions(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30.0),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
          child: Container(
            width: 60,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              gradient: LinearGradient(
                colors: [
                  Colors.white.withOpacity(0.3),
                  Colors.white.withOpacity(0.1),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(30.0),
              border: Border.all(color: Colors.white.withOpacity(0.3)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                IconButton(
                  icon: const Icon(Icons.camera_alt, color: Colors.white),
                  onPressed: widget.openCamera,
                ),
                IconButton(
                  icon: const Icon(Icons.collections, color: Colors.white),
                  onPressed: _toggleGridState,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /*Future<void> _openCamera() async {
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
  }*/

  @override
  Widget build(BuildContext context) {
    final bool isMediaPermissionGranted = _imagesPermissionStatus.isGranted ||
        _videosPermissionStatus.isGranted;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      body: Stack(
        children: [
          if (isMediaPermissionGranted)
            RefreshIndicator(
        onRefresh:() async{
          refreshMediaList();
    },
                child: _mediaList.isEmpty && !_isLoading
                    ? const Center(child: Text('No photos or videos found.'))
                    : CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    SliverAppBar(
                      backgroundColor: Colors.transparent,
                      expandedHeight: 70,
                      floating: true,
                      pinned: true,
                      flexibleSpace: FlexibleSpaceBar(
                        background: AnimatedBuilder(
                          animation: _blurAnimation,
                          builder: (context, child) {
                            return BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: _blurAnimation.value, sigmaY: _blurAnimation.value),
                              child: Container(
                                color: Colors.black.withOpacity(0.3),
                                // Content of the app bar
                              ),
                            );
                          },
                        ),
                      ),
                      title: Text(
                        'Photos',
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          shadows: [
                            const Shadow(
                              blurRadius: 6.0,
                              color: Colors.black87,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                      actions: [
                        _buildAnimatedGlassButton(icon: Icons.search, onPressed: () {}),
                        const SizedBox(width: 10),
                        _buildAnimatedGlassButton(icon: Icons.auto_awesome, onPressed: _showGenAiNotification),
                        const SizedBox(width: 10),
                        _buildAnimatedGlassButton(icon: Icons.more_vert, onPressed: _showSettingsDialog),
                      ],
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.only(top: 2.0, left: 4.0, right: 4.0),
                      sliver: SliverGrid.builder(
                        gridDelegate: _getGridDelegate(),
                        itemCount: _mediaList.length + (_isLoading ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _mediaList.length) {
                            return const Center(child: CircularProgressIndicator());
                          }
                          final AssetEntity entity = _mediaList[index];
                          return GestureDetector(
                            onTap: () => _showMediaFullScreen(entity),
                            child: FutureBuilder<Uint8List?>(
                              future: entity.thumbnailData,
                              builder: (context, snapshot) {
                                if (snapshot.connectionState == ConnectionState.done && snapshot.data != null) {
                                  return _buildMediaTile(entity, snapshot.data!);
                                } else {
                                  return const Center(child: CircularProgressIndicator());
                                }
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    )

          else
          // Existing permission denied UI
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Media access is required to view photos and videos.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () async {
                      if (_imagesPermissionStatus.isPermanentlyDenied ||
                          _videosPermissionStatus.isPermanentlyDenied) {
                        openAppSettings();
                      } else {
                        await _checkAndRequestPermissions();
                      }
                    },
                    child: Text(
                      _imagesPermissionStatus.isPermanentlyDenied ||
                          _videosPermissionStatus.isPermanentlyDenied
                          ? 'Open App Settings'
                          : 'Grant Media Access',
                    ),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.bottomRight,
            child: _buildGlassmorphicBottomActions(context),
          ),
        ],
      ),
    );
  }
}