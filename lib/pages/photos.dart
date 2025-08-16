import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'dart:io';
import 'dart:ui';
import 'dart:typed_data';

import '../providers/themes.dart'; // Import for Uint8List

class PhotosScreen extends StatefulWidget {
  const PhotosScreen({super.key});

  @override
  State<PhotosScreen> createState() => PhotosScreenState();
}

class PhotosScreenState extends State<PhotosScreen> with WidgetsBindingObserver {
  List<AssetEntity> _mediaList = [];
  int _currentPage = 0;
  int _lastPage = 0;
  bool _isLoading = false;
  final ScrollController _scrollController = ScrollController();
  VideoPlayerController? _videoPlayerController;

  // New state variable to track permission status
  PermissionStatus _imagesPermissionStatus = PermissionStatus.denied;
  PermissionStatus _videosPermissionStatus = PermissionStatus.denied;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAndRequestPermissions(); // Initial check and request
    _scrollController.addListener(() {
      if (_scrollController.position.pixels == _scrollController.position.maxScrollExtent && !_isLoading) {
        _loadMoreMedia();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    _videoPlayerController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // When the app resumes, re-check permissions and reload media if granted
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
    // Check current status first
    final PermissionStatus imagesStatus = await Permission.photos.status;
    final PermissionStatus videosStatus = await Permission.videos.status;

    setState(() {
      _imagesPermissionStatus = imagesStatus;
      _videosPermissionStatus = videosStatus;
    });

    // Check if at least one of the media permissions is granted
    if (imagesStatus.isGranted || videosStatus.isGranted) {
      _mediaList.clear();
      _currentPage = 0;
      _lastPage = 0;
      await _loadMedia();
    } else {
      // If neither is granted, request both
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
      type: RequestType.common, // Request both images and videos
      hasAll: true, // Request the "All Photos" album
    ).then((list) => list.firstWhere((element) => element.isAll, orElse: () => list.first));


    if (album == null) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    final List<AssetEntity> media = await album.getAssetListPaged(
      page: _currentPage,
      size: 50, // Load 50 items at a time
    );

    setState(() {
      _mediaList.addAll(media);
      _isLoading = false;
      if (media.length < 50) {
        _lastPage = _currentPage; // Mark as last page if fewer items than requested
      } else {
        _currentPage++;
      }
    });
  }

  Future<void> _loadMoreMedia() async {
    if (_isLoading || _currentPage > _lastPage || (_imagesPermissionStatus != PermissionStatus.granted && _videosPermissionStatus != PermissionStatus.granted)) return; // Prevent multiple loads or beyond last page
    await _loadMedia();
  }

  Future<void> _showMediaFullScreen(AssetEntity entity) async {
    File? mediaFile; // Declare mediaFile here, outside the if block

    if (entity.type == AssetType.video) {
      mediaFile = await entity.file;
      if (mediaFile != null) {
        _videoPlayerController = VideoPlayerController.file(mediaFile)
          ..initialize().then((_) {
            if(mounted) setState(() {});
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
                : const CircularProgressIndicator(), // Show loading if file not ready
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

    // Dispose video controller when returning from full screen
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
                        // You can add more settings here
                        ListTile(
                          leading: const Icon(Icons.info_outline, color: Colors.white),
                          title: const Text('About', style: TextStyle(color: Colors.white)),
                          onTap: () {
                            Navigator.pop(context);
                            // Navigate to about page or show info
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
          // A16-like switch style (this is a conceptual implementation)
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
  @override
  Widget build(BuildContext context) {
    final bool isMediaPermissionGranted = _imagesPermissionStatus.isGranted || _videosPermissionStatus.isGranted;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Photos'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {
              //Navigator.of(context).push(MaterialPageRoute(builder: (context) => const SearchScreen()));
            },
          ),
          IconButton(
            icon: const Icon(Icons.auto_awesome),
            onPressed: _showGenAiNotification,
          ),
          IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: _showSettingsDialog,
          ),
        ],
      ),
      body: isMediaPermissionGranted
          ? (_mediaList.isEmpty && !_isLoading
          ? const Center(child: Text('No photos or videos found.'))
          : GridView.builder(
        controller: _scrollController,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 4.0,
          mainAxisSpacing: 4.0,
        ),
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
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.memory(
                        snapshot.data!,
                        fit: BoxFit.cover,
                      ),
                      if (entity.type == AssetType.video)
                        const Positioned(
                          bottom: 4,
                          right: 4,
                          child: Icon(Icons.play_circle_fill, color: Colors.white),
                        ),
                    ],
                  );
                } else {
                  return const Center(child: CircularProgressIndicator());
                }
              },
            ),
          );
        },
      ))
          : Center(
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
                if (_imagesPermissionStatus.isPermanentlyDenied || _videosPermissionStatus.isPermanentlyDenied) {
                  openAppSettings();
                } else {
                  await _checkAndRequestPermissions();
                }
              },
              child: Text(
                _imagesPermissionStatus.isPermanentlyDenied || _videosPermissionStatus.isPermanentlyDenied
                    ? 'Open App Settings'
                    : 'Grant Media Access',
              ),
            ),
          ],
        ),
      ),
    );
  }
}


