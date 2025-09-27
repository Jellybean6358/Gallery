import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'dart:ui';
import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'dart:math';
import '../providers/themes.dart';
import 'search.dart';
import '../pages/favorites.dart';
import 'package:image/image.dart' as img;

enum GridState { square, original, fun, random }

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

// Utility function to get the appropriate blur color based on the current theme
Color _getGlassOverlayColor(BuildContext context) {
  final isDarkMode = Theme.of(context).brightness == Brightness.dark;
  return isDarkMode ? Colors.white : Colors.black;
}

class AnimatedGlassButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  const AnimatedGlassButton({super.key,required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return _AnimatedGlassButton(icon: icon, onPressed: onPressed);
  }
}

class _AnimatedGlassButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onPressed;

  const _AnimatedGlassButton(
      {super.key, required this.icon, required this.onPressed});

  @override
  State<_AnimatedGlassButton> createState() => _AnimatedGlassButtonState();
}

  class _AnimatedGlassButtonState extends State<_AnimatedGlassButton>{
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final overlayColor = _getGlassOverlayColor(context); // Adaptive color

    return AnimatedScale(
      scale: _pressed ? 0.9 : 1.0,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          // Use a contrasting splash/highlight color
          splashColor: overlayColor.withOpacity(0.2),
          highlightColor: overlayColor.withOpacity(0.1),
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
                  color: overlayColor.withOpacity(0.15), // Adaptive container color
                  border: Border.all(color: overlayColor.withOpacity(0.25)), // Adaptive border
                  shape: BoxShape.circle,
                ),
                child: Icon(
                    widget.icon,
                    color: Theme.of(context).colorScheme.onSurface, // Adaptive icon color
                    size: 20
                ),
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
  final Set<String> _favorites = {};
  Map<DateTime, List<AssetEntity>> _mediaGroupedByDate = {};
  int _currentPage = 0;
  int _lastPage = 0;
  bool _isLoading = false;

  final ScrollController _scrollController = ScrollController();
  VideoPlayerController? _videoPlayerController;
  GridState _gridState = GridState.square;

  final PageController _pageController = PageController();

  PermissionStatus _imagesPermissionStatus = PermissionStatus.denied;
  PermissionStatus _videosPermissionStatus = PermissionStatus.denied;

  late final AnimationController _blurController;
  late final Animation<double> _blurAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAndRequestPermissions();

    // 🎯 Optimization: AnimationController is fine, just ensure vsync is used
    _blurController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _blurAnimation = Tween<double>(begin: 0, end: 15.0).animate(_blurController);

    _scrollController.addListener(_scrollListener);
  }

  // Optimization: Extracted scroll listener logic for cleanliness and separation
  void _scrollListener() {
    if (_scrollController.position.userScrollDirection == ScrollDirection.reverse) {
      _blurController.forward();
    } else if (_scrollController.position.userScrollDirection == ScrollDirection.forward) {
      if (_scrollController.position.pixels < 10) {
        _blurController.reverse();
      }
    }
    // Only load more if not currently loading
    if (_scrollController.position.pixels == _scrollController.position.maxScrollExtent && !_isLoading) {
      _loadMoreMedia();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.removeListener(_scrollListener);
    _scrollController.dispose();
    _videoPlayerController?.dispose();
    _blurController.dispose();
    _pageController.dispose();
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
    _mediaGroupedByDate.clear();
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
      _mediaGroupedByDate.clear();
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

    // setState(() {
    //   _isLoading = true;
    // });

    // Use a local variable for AssetPathEntity to avoid repeated calls
    AssetPathEntity? album;
    try {
      album = await PhotoManager.getAssetPathList(
        type: RequestType.common,
        hasAll: true,
      ).then((list) => list.firstWhere((element) => element.isAll, orElse: () => list.first));
    } catch (e) {
      debugPrint('Error loading albums: $e');
      setState(() => _isLoading = false);
      return;
    }

    if (album == null) {
      setState(() => _isLoading = false);
      return;
    }

    final List<AssetEntity> media = await album.getAssetListPaged(
      page: _currentPage,
      size: 50,
    );

    if (!mounted) return;

    setState(() {
      _mediaList.addAll(media);
      _groupMediaByDate();
      _isLoading = false;
      if (media.length < 50) {
        _lastPage = _currentPage;
      } else {
        _currentPage++;
      }
    });
  }

  void _groupMediaByDate() {
    _mediaGroupedByDate = {};
    for (var entity in _mediaList) {
      final date = DateTime(entity.createDateTime.year, entity.createDateTime.month, entity.createDateTime.day);
      if (!_mediaGroupedByDate.containsKey(date)) {
        _mediaGroupedByDate[date] = [];
      }
      _mediaGroupedByDate[date]!.add(entity);
    }
  }

  Future<void> _loadMoreMedia() async {
    if (_isLoading || _currentPage > _lastPage || (_imagesPermissionStatus != PermissionStatus.granted && _videosPermissionStatus != PermissionStatus.granted)) return;
    await _loadMedia();
  }

  void _toggleFavorite(AssetEntity entity) {
    setState(() {
      if (_favorites.contains(entity.id)) {
        _favorites.remove(entity.id);
      } else {
        _favorites.add(entity.id);
      }
    });
  }

  bool _isFavorite(AssetEntity entity) {
    return _favorites.contains(entity.id);
  }

  Future<void> _showMediaFullScreen(int initialIndex) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => FullScreenMediaViewer(
          mediaList: _mediaList,
          initialIndex: initialIndex,
          isFavorite: _isFavorite,
          onToggleFavorite: _toggleFavorite,
        ),
      ),
    );
  }

  void _showSettingsDialog() {
    final overlayColor = _getGlassOverlayColor(context); // Adaptive color
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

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
                    // Adaptive container color and border
                    color: overlayColor.withOpacity(0.2),
                    gradient: LinearGradient(
                      colors: [
                        Theme.of(context).colorScheme.primary.withOpacity(0.5),
                        Theme.of(context).colorScheme.secondary.withOpacity(0.5),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24.0),
                    border: Border.all(color: overlayColor.withOpacity(0.4)),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildThemeSwitcher(isDarkMode),
                        const SizedBox(height: 20),
                        ListTile(
                          // Adaptive text and icon color
                          leading: Icon(Icons.info_outline, color: Theme.of(context).colorScheme.onSurface),
                          title: Text('About', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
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

  Widget _buildThemeSwitcher(bool isDarkMode) {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        // Adaptive text and icon color
        final textColor = Theme.of(context).colorScheme.onSurface;

        return SwitchListTile(
          title: Text(
            'Dark Mode',
            style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
          ),
          secondary: Icon(
            themeProvider.themeMode == ThemeMode.dark ? Icons.dark_mode : Icons.light_mode,
            color: textColor,
          ),
          value: themeProvider.themeMode == ThemeMode.dark,
          onChanged: (value) {
            themeProvider.toggleTheme(value);
          },
          activeColor: Colors.teal,
          inactiveThumbColor: isDarkMode ? Colors.blueGrey.shade700 : Colors.blueGrey,
          activeTrackColor: Colors.teal.shade200,
          inactiveTrackColor: isDarkMode ? Colors.blueGrey.shade300 : Colors.blueGrey.shade200,
        );
      },
    );
  }

  void _showGenAiNotification() {
    final snackBar = SnackBar(
      content: Text(
        'AI features coming soon!',
        // Text color should contrast with primary background
        style: TextStyle(color: Theme.of(context).colorScheme.onPrimary),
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
          _gridState = GridState.random;
          break;
        case GridState.random:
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
      case GridState.random:
        return const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 5,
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

    // Adaptive icon color
    final iconColor = Theme.of(context).colorScheme.onBackground;

    return Stack(
      fit: StackFit.expand,
      children: [
        imageWidget,
        if (entity.type == AssetType.video)
          Positioned(
            bottom: 4,
            right: 4,
            child: Icon(Icons.play_circle_fill, color: iconColor),
          ),
      ],
    );
  }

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
    final overlayColor = _getGlassOverlayColor(context); // Adaptive color
    final iconColor = Theme.of(context).colorScheme.onSurface; // Adaptive icon color

      return ClipRRect(
        borderRadius: BorderRadius.circular(30.0),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
          child: Container(
            width: 60,
            decoration: BoxDecoration(
              // Adaptive container color and border
              color: overlayColor.withOpacity(0.2),
              gradient: LinearGradient(
                colors: [
                  overlayColor.withOpacity(0.3),
                  overlayColor.withOpacity(0.1),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(30.0),
              border: Border.all(color: overlayColor.withOpacity(0.3)),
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
                  icon: Icon(Icons.camera_alt, color: iconColor),
                  onPressed: widget.openCamera,
                ),
                IconButton(
                  icon: Icon(Icons.collections, color: iconColor),
                  onPressed: _toggleGridState,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isMediaPermissionGranted = _imagesPermissionStatus.isGranted || _videosPermissionStatus.isGranted;
    // Adaptive text and background color for the main screen
    final appBarTextColor = Theme.of(context).colorScheme.onSurface;
    final blurOverlayColor = Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white;
    final double bottomSafeArea=MediaQuery.of(context).padding.bottom;

    return PageView(
      controller: _pageController,
      onPageChanged: (index) {
        if (index == 1) {
          // You can perform some action when the page is changed to the Favorites page.
        }
      },
      children: [
        Scaffold(
          backgroundColor: Theme.of(context).colorScheme.background,
          body: Stack(
            children: [
              if (isMediaPermissionGranted)
                RefreshIndicator(
                  onRefresh: () async {
                    refreshMediaList();
                  },
                  child: _mediaList.isEmpty && !_isLoading
                      ? Center(child: Text('No photos or videos found.', style: TextStyle(color: appBarTextColor)))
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
                                // Adaptive blur background color
                                child: Container(color: blurOverlayColor.withOpacity(0.3)),
                              );
                            },
                          ),
                        ),
                        title: Text(
                          'Photos',
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            // Adaptive text color
                            color: appBarTextColor,
                            fontWeight: FontWeight.bold,
                            // Adaptive shadow color for contrast
                            shadows: [Shadow(blurRadius: 6.0, color: appBarTextColor.withOpacity(0.5), offset: const Offset(0, 1))],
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
                      ..._mediaGroupedByDate.keys.map((date) {
                        final mediaForDate = _mediaGroupedByDate[date]!;
                        return SliverList(
                          delegate: SliverChildListDelegate([
                            Padding(
                              padding: const EdgeInsets.only(top: 16.0, bottom: 8.0, left: 16.0),
                              child: Text(
                                DateFormat('EEEE d, y').format(date),
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  // Adaptive text color
                                  color: Theme.of(context).colorScheme.onBackground,
                                ),
                              ),
                            ),
                            _gridState == GridState.random
                                ? _buildRandomSizedGrid(mediaForDate)
                                : GridView.builder(
                              physics: const NeverScrollableScrollPhysics(),
                              shrinkWrap: true,
                              padding: const EdgeInsets.symmetric(horizontal: 4.0),
                              gridDelegate: _getGridDelegate(),
                              itemCount: mediaForDate.length,
                              itemBuilder: (context, index) {
                                final entity = mediaForDate[index];
                                final globalIndex = _mediaList.indexOf(entity);
                                return GestureDetector(
                                  onTap: () => _showMediaFullScreen(globalIndex),
                                  child: FutureBuilder<Uint8List?>(
                                    future: entity.thumbnailData,
                                    builder: (context, snapshot) {
                                      if (snapshot.connectionState == ConnectionState.done && snapshot.data != null) {
                                        return _buildMediaTile(entity, snapshot.data!);
                                      } else {
                                        return Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary));
                                      }
                                    },
                                  ),
                                );
                              },
                            ),
                          ]),
                        );
                      }).toList(),
                      if (_isLoading)
                        SliverToBoxAdapter(
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary),
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              else
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Media access is required to view photos and videos.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.onBackground), // Adaptive text color
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: () async {
                          if (_imagesPermissionStatus.isPermanentlyDenied || _videosPermissionStatus.isPermanentlyDenied) {
                            openAppSettings();
                          } else {
                            await _checkAndRequestPermissions();
                          }
                        },
                        child: Text(_imagesPermissionStatus.isPermanentlyDenied || _videosPermissionStatus.isPermanentlyDenied ? 'Open App Settings' : 'Grant Media Access'),
                      ),
                    ],
                  ),
                ),
              Align(
                alignment: Alignment.bottomRight,
                child:Padding(
                  padding: EdgeInsets.only(
                    right:16.0,
                    bottom: bottomSafeArea+16.0,
                  ),
                child: _buildGlassmorphicBottomActions(context),
              ),
              ),
            ],
          ),
        ),
        FavoritesPage(
          favorites: _mediaList.where((entity) => _favorites.contains(entity.id)).toList(),
          onToggleFavorite: _toggleFavorite,
          onViewMedia: _showMediaFullScreen,
        ),
      ],
    );
  }

  Widget _buildRandomSizedGrid(List<AssetEntity> mediaForDate) {
    List<Widget> gridItems = [];
    Random random = Random();

    for (int i = 0; i < mediaForDate.length; i += 5) {
      final endIndex = (i + 5 > mediaForDate.length) ? mediaForDate.length : i + 5;
      final rowEntities = mediaForDate.sublist(i, endIndex);

      gridItems.add(
        Padding(
          padding: const EdgeInsets.all(4.0),
          child: Row(
            children: rowEntities.map((entity) {
              final flexFactor = random.nextInt(3) + 2;
              return Expanded(
                flex: flexFactor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.0),
                  child: AspectRatio(
                    aspectRatio: random.nextDouble() * 0.5 + 0.8,
                    child: GestureDetector(
                      onTap: () {
                        final globalIndex = _mediaList.indexOf(entity);
                        _showMediaFullScreen(globalIndex);
                      },
                      child: FutureBuilder<Uint8List?>(
                        future: entity.thumbnailData,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState == ConnectionState.done && snapshot.data != null) {
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(8.0),
                              child: Image.memory(snapshot.data!, fit: BoxFit.cover),
                            );
                          } else {
                            return Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary));
                          }
                        },
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      );
    }
    return Column(children: gridItems);
  }
}

// -----------------------------------------------------------------------------
// New Full-Screen Media Viewer
// -----------------------------------------------------------------------------

class FullScreenMediaViewer extends StatefulWidget {

  const FullScreenMediaViewer({
    super.key,
    required this.mediaList,
    required this.initialIndex,
    required this.isFavorite,
    required this.onToggleFavorite,
  });

  final List<AssetEntity> mediaList;
  final int initialIndex;
  final bool Function(AssetEntity) isFavorite;
  final Function(AssetEntity) onToggleFavorite;

  @override
  State<FullScreenMediaViewer> createState() => _FullScreenMediaViewerState();
}

class _FullScreenMediaViewerState extends State<FullScreenMediaViewer> {
  late PageController _pageController;
  late AssetEntity _currentEntity;
  VideoPlayerController? _videoPlayerController;
  bool _isUiVisible = true;
  Color _reflectionColor = Colors.black; // Default to black for full screen viewer

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: widget.initialIndex);
    _currentEntity = widget.mediaList[widget.initialIndex];
    _initializeMedia(_currentEntity);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _videoPlayerController?.dispose();
    super.dispose();
  }

  void _initializeMedia(AssetEntity entity) {
    _videoPlayerController?.dispose();
    _videoPlayerController = null;
    _updateReflectionColor(entity);

    if (entity.type == AssetType.video) {
      _initializeVideoPlayer(entity);
    }
  }

  void _initializeVideoPlayer(AssetEntity entity) async {
    final file = await entity.file;
    if (file != null) {
      _videoPlayerController = VideoPlayerController.file(file);
      // Ensure we check if the widget is mounted before setting up the player
      await _videoPlayerController!.initialize().then((_) {
        if (mounted) setState(() {});
        _videoPlayerController?.play();
      }).catchError((error) {
        if (mounted) setState(() {});
        debugPrint('Video Player initialization error: $error');
      });
    }
  }

  Future<void> _updateReflectionColor(AssetEntity entity) async {
    final file = await entity.file;
    if (file == null || entity.type != AssetType.image) {
      if (mounted) setState(() { _reflectionColor = Colors.black; });
      return;
    }
    //heavy work sync code
    final bytes = await file.readAsBytes();
    final image = img.decodeImage(bytes);

    if (image != null) {
      final pixel = image.getPixelSafe(image.width ~/ 2, image.height ~/ 2);
      final avgColor = Color.fromARGB(pixel.a.toInt(), pixel.r.toInt(), pixel.g.toInt(), pixel.b.toInt());

      if(mounted){
        setState(() {
          // Use a slight opacity for the 'reflection' effect
          _reflectionColor = avgColor.withOpacity(0.5);
        });
      }
    }//heavy work sync code ends
  }

  void _onPageChanged(int index) {
    if (!mounted) return;
    setState(() {
      _currentEntity = widget.mediaList[index];
      _initializeMedia(_currentEntity);
    });
  }

  Future<void> _shareMedia() async {
    final file = await _currentEntity.file;
    if (file != null) {
      await Share.shareXFiles([XFile(file.path)], text: 'Check out this photo!');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Determine a default text/icon color for the full-screen view
    const colorOnBlack = Colors.white;

    final double bottomSafeArea=MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          GestureDetector(
            onTap: () {
              setState(() {
                _isUiVisible = !_isUiVisible;
              });
            },
            child: PageView.builder(
              controller: _pageController,
              itemCount: widget.mediaList.length,
              onPageChanged: _onPageChanged,
              itemBuilder: (context, index) {
                final entity = widget.mediaList[index];
                return Center(
                  child: entity.type == AssetType.image
                      ? FutureBuilder<File?>(
                    future: entity.file,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.done && snapshot.data != null) {
                        return Image.file(
                          snapshot.data!,
                          fit: BoxFit.contain,
                        );
                      } else {
                        return Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary));
                      }
                    },
                  )
                      : (_videoPlayerController != null && _videoPlayerController!.value.isInitialized
                      ? AspectRatio(
                    aspectRatio: _videoPlayerController!.value.aspectRatio,
                    child: VideoPlayer(_videoPlayerController!),
                  )
                      : Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary))),
                );
              },
            ),
          ),

          // Top UI - Date and Back Button
          AnimatedOpacity(
            opacity: _isUiVisible ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 16, right: 16, left: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        // Uses reflection color for a cool look, but keep text white
                        color: _reflectionColor.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat('MMMM d, y').format(_currentEntity.createDateTime),
                            style: const TextStyle(color: colorOnBlack, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            DateFormat('h:mm a').format(_currentEntity.createDateTime),
                            style: TextStyle(color: colorOnBlack.withOpacity(0.8), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    _GlassyButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icons.close,
                      color: _reflectionColor,
                      iconColor: colorOnBlack, // Explicitly set icon color to white for black background
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom UI - Floating Bar (centered) and Share Button (left)
          AnimatedOpacity(
            opacity: _isUiVisible ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: bottomSafeArea+24.0),
                    child: _GlassyBottomBar(
                      isFavorite: widget.isFavorite(_currentEntity),
                      onToggleFavorite: () => widget.onToggleFavorite(_currentEntity),
                      color: _reflectionColor,
                      iconColor: colorOnBlack, // Explicitly set icon color to white
                    ),
                  ),
                ),
                Positioned(
                  left: 24,
                  bottom: bottomSafeArea+24,
                  child: _GlassyButton(
                    onPressed: _shareMedia,
                    icon: Icons.share,
                    color: _reflectionColor,
                    iconColor: colorOnBlack, // Explicitly set icon color to white
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Reusable Glassy Button Widget
class _GlassyButton extends StatelessWidget {


  const _GlassyButton({
    required this.onPressed,
    required this.icon,
    required this.color,
    this.iconColor = Colors.white, // Default to white for most use cases
  });
  final VoidCallback onPressed;
  final IconData icon;
  final Color color;
  // New: Adaptive Icon Color
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
        child: Container(
          width: 56, // Match height of bottom bar
          height: 56, // Match height of bottom bar
          decoration: BoxDecoration(
            color: color.withOpacity(0.2), // Use dynamic color
            border: Border.all(color: color.withOpacity(0.4)),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            // Use the adaptive iconColor
            icon: Icon(icon, color: iconColor),
            onPressed: onPressed,
          ),
        ),
      ),
    );
  }
}

// Reusable Glassy Bottom Bar Widget
class _GlassyBottomBar extends StatelessWidget {


  const _GlassyBottomBar({
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.color,
    this.iconColor = Colors.white, // Default to white
  });
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final Color color;
  // New: Adaptive Icon Color
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
        child: Container(
          height: 56, // Fixed height for all buttons
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: color.withOpacity(0.2),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: color.withOpacity(0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: Icon(
                  isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: isFavorite ? Colors.red : iconColor, // Use adaptive iconColor for non-favorite
                ),
                onPressed: onToggleFavorite,
              ),
              IconButton(
                icon: Icon(Icons.auto_awesome, color: iconColor),
                onPressed: () {},
              ),
              IconButton(
                icon: Icon(Icons.edit, color: iconColor),
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
  }
}