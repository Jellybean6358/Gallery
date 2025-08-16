import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'dart:typed_data'; // For Uint8List
import 'dart:collection'; // For Queue

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<AssetEntity> _searchResults = [];
  List<AssetEntity> _recentlyTakenPhotos = [];
  Queue<String> _searchHistory = Queue<String>(); // Max 3 searches

  @override
  void initState() {
    super.initState();
    _loadRecentlyTakenPhotos();
    _loadSearchHistory();
  }

  Future<void> _loadRecentlyTakenPhotos() async {
    final AssetPathEntity? album = await PhotoManager.getAssetPathList(
      type: RequestType.image,
    ).then((list) => list.firstWhere((element) => element.isAll, orElse: () => list.first));

    if (album != null) {
      final List<AssetEntity> recentPhotos = await album.getAssetListPaged(
        page: 0,
        size: 5, // Get a few recently taken photos
      );
      setState(() {
        _recentlyTakenPhotos = recentPhotos;
      });
    }
  }

  void _loadSearchHistory() {
    // In a real app, you'd load this from SharedPreferences or similar
    // For now, it's just an in-memory queue.
    // Example: _searchHistory.add('beach'); _searchHistory.add('mountains');
  }

  void _addSearchToHistory(String query) {
    if (query.trim().isEmpty) return;
    if (_searchHistory.contains(query)) {
      _searchHistory.remove(query); // Move to front if already exists
    }
    _searchHistory.addFirst(query);
    if (_searchHistory.length > 3) {
      _searchHistory.removeLast();
    }
    setState(() {}); // Refresh chips
    // In a real app, save to SharedPreferences here
  }

  Future<void> _performSearch(String query) async {
    if (query.isEmpty) {
      setState(() {
        _searchResults.clear();
      });
      return;
    }

    _addSearchToHistory(query);

    // This is a very basic search (by title). For robust search,
    // you'd need to consider EXIF data, tags, etc., which is complex.
    // PhotoManager primarily provides file access, not content search.
    // For actual content search, you might need third-party services or
    // implement your own indexing.

    // For demonstration, we'll just filter existing fetched assets.
    // In a real app, you might fetch assets based on creation date or other metadata
    // that `photo_manager` can provide.

    // For a realistic search based on file names or limited metadata,
    // you'd typically iterate through all photos (potentially large dataset)
    // or use platform-specific APIs for content searching.

    // For this example, let's assume we're searching for photos with titles
    // containing the query. This is a simplification.
    List<AssetEntity> allAssets = [];
    final AssetPathEntity? album = await PhotoManager.getAssetPathList(
      type: RequestType.common,
    ).then((list) => list.firstWhere((element) => element.isAll, orElse: () => list.first));

    if (album != null) {
      allAssets = await album.getAssetListRange(start: 0, end: 1000); // Fetch a reasonable range
    }

    final filteredResults = allAssets.where((asset) {
      final title = asset.title?.toLowerCase() ?? '';
      return title.contains(query.toLowerCase());
    }).toList();

    setState(() {
      _searchResults = filteredResults;
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Search photos and videos...',
            border: InputBorder.none,
            suffixIcon: IconButton(
              icon: const Icon(Icons.clear),
              onPressed: () {
                _searchController.clear();
                setState(() {
                  _searchResults.clear();
                });
              },
            ),
          ),
          onSubmitted: _performSearch,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Wrap(
              spacing: 8.0,
              children: _searchHistory.map((query) {
                return ActionChip(
                  label: Text(query),
                  onPressed: () {
                    _searchController.text = query;
                    _performSearch(query);
                  },
                );
              }).toList(),
            ),
          ),
          const Divider(),
          if (_searchController.text.isEmpty && _searchResults.isEmpty)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text(
                      'Recently Taken Photos:',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Expanded(
                    child: GridView.builder(
                      padding: const EdgeInsets.all(8.0),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 4.0,
                        mainAxisSpacing: 4.0,
                      ),
                      itemCount: _recentlyTakenPhotos.length,
                      itemBuilder: (context, index) {
                        final AssetEntity entity = _recentlyTakenPhotos[index];
                        return FutureBuilder<Uint8List?>(
                          future: entity.thumbnailData,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState == ConnectionState.done && snapshot.data != null) {
                              return Image.memory(
                                snapshot.data!,
                                fit: BoxFit.cover,
                              );
                            } else {
                              return const Center(child: CircularProgressIndicator());
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            )
          else if (_searchResults.isNotEmpty)
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(8.0),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 4.0,
                  mainAxisSpacing: 4.0,
                ),
                itemCount: _searchResults.length,
                itemBuilder: (context, index) {
                  final AssetEntity entity = _searchResults[index];
                  return FutureBuilder<Uint8List?>(
                    future: entity.thumbnailData,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.done && snapshot.data != null) {
                        return Image.memory(
                          snapshot.data!,
                          fit: BoxFit.cover,
                        );
                      } else {
                        return const Center(child: CircularProgressIndicator());
                      }
                    },
                  );
                },
              ),
            )
          else
            const Expanded(
              child: Center(
                child: Text('No results found.'),
              ),
            ),
        ],
      ),
    );
  }
}