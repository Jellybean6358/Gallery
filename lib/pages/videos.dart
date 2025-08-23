import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';
import 'dart:io';
import 'dart:typed_data';

class VideosScreen extends StatefulWidget {
  const VideosScreen({super.key});

  @override
  State<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends State<VideosScreen> {
  // Corrected list type to hold VideoItem objects
  final List<VideoItem> _videoList = [];
  bool _isLoading = false;
  int _currentPage = 0;
  final int _pageSize = 20;
  bool _canLoadMore = true;

  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadVideos();

    // Add listener for scroll-based pagination
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent - 200 &&
          !_isLoading &&
          _canLoadMore) {
        _loadVideos();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadVideos() async {
    if (_isLoading || !_canLoadMore) return;
    setState(() {
      _isLoading = true;
    });

    final List<AssetPathEntity> albums = await PhotoManager.getAssetPathList(
      type: RequestType.video,
    );

    if (albums.isEmpty) {
      setState(() {
        _isLoading = false;
        _canLoadMore = false;
      });
      return;
    }

    final AssetPathEntity album =
    albums.firstWhere((element) => element.isAll, orElse: () => albums.first);

    final List<AssetEntity> videoEntities = await album.getAssetListPaged(
      page: _currentPage,
      size: _pageSize,
    );

    if (videoEntities.isEmpty) {
      setState(() {
        _isLoading = false;
        _canLoadMore = false;
      });
      return;
    }

    List<VideoItem> newVideoItems = [];
    for (var entity in videoEntities) {
      final item = VideoItem(entity);
      item.thumbnailData = await entity.thumbnailDataWithSize(
        const ThumbnailSize(200, 200),
        quality: 85,
      );
      newVideoItems.add(item);
    }

    // Call setState once after all items have been processed
    setState(() {
      _videoList.addAll(newVideoItems);
      _isLoading = false;
      _currentPage++;
      if (videoEntities.length < _pageSize) {
        _canLoadMore = false;
      }
    });
  }

  // Method to navigate to a full-screen video player
  Future<void> _playVideoFullScreen(AssetEntity videoEntity) async {
    final File? file = await videoEntity.file;
    if (file != null && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => FullScreenVideoPlayer(videoFile: file),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Videos'),
      ),
      body: _videoList.isEmpty && !_isLoading && !_canLoadMore
          ? const Center(child: Text('No videos found.'))
          : ListView.builder(
        controller: _scrollController,
        itemCount: _videoList.length + (_isLoading ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == _videoList.length) {
            return _canLoadMore
                ? const Center(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: CircularProgressIndicator(),
              ),
            )
                : const SizedBox.shrink();
          }

          final videoItem = _videoList[index];
          return VideoListItem(
            videoItem: videoItem,
            onTap: () => _playVideoFullScreen(videoItem.entity),
          );
        },
      ),
    );
  }
}

class VideoListItem extends StatelessWidget {
  final VideoItem videoItem;
  final VoidCallback onTap;

  const VideoListItem({
    super.key,
    required this.videoItem,
    required this.onTap,
  });

  String _formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = twoDigits(d.inHours);
    final minutes = twoDigits(d.inMinutes.remainder(60));
    final seconds = twoDigits(d.inSeconds.remainder(60));
    return [
      if (d.inHours > 0) hours,
      minutes,
      seconds,
    ].join(':');
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Row(
            children: [
              Container(
                width: 100,
                height: 75,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(8.0),
                ),
                child: videoItem.thumbnailData != null
                    ? ClipRRect(
                  borderRadius: BorderRadius.circular(8.0),
                  child: Image.memory(
                    videoItem.thumbnailData!,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return const Icon(Icons.broken_image, color: Colors.grey);
                    },
                  ),
                )
                    : const Center(child: Icon(Icons.videocam, color: Colors.grey)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      videoItem.entity.title ?? 'Untitled Video',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Duration: ${_formatDuration(Duration(seconds: videoItem.entity.duration))}',
                      style: TextStyle(color: Colors.grey[600], fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.play_circle_outline, color: Colors.blueAccent),
            ],
          ),
        ),
      ),
    );
  }
}

class FullScreenVideoPlayer extends StatefulWidget {
  final File videoFile;

  const FullScreenVideoPlayer({super.key, required this.videoFile});

  @override
  State<FullScreenVideoPlayer> createState() => _FullScreenVideoPlayerState();
}

class _FullScreenVideoPlayerState extends State<FullScreenVideoPlayer> {
  late VideoPlayerController _controller;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(widget.videoFile)
      ..initialize().then((_) {
        // Ensure the first frame is shown and update the state
        setState(() {});
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    setState(() {
      _isPlaying = !_isPlaying;
      if (_isPlaying) {
        _controller.play();
      } else {
        _controller.pause();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.videoFile.path.split('/').last),
      ),
      body: Center(
        child: _controller.value.isInitialized
            ? Stack(
          alignment: Alignment.center,
          children: [
            AspectRatio(
              aspectRatio: _controller.value.aspectRatio,
              child: VideoPlayer(_controller),
            ),
            InkWell(
              onTap: _togglePlayPause,
              child: AnimatedOpacity(
                opacity: _isPlaying ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 300),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isPlaying ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                    size: 70.0,
                  ),
                ),
              ),
            ),
          ],
        )
            : const CircularProgressIndicator(),
      ),
    );
  }
}

class VideoItem {
  final AssetEntity entity;
  Uint8List? thumbnailData;

  VideoItem(this.entity);
}