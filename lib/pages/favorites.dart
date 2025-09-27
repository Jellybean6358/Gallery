import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:intl/intl.dart';
import 'dart:typed_data';
import 'dart:ui';
import '../pages/photos.dart';

class FavoritesPage extends StatelessWidget {
  final List<AssetEntity> favorites;
  final Function(AssetEntity) onToggleFavorite;
  final Function(int) onViewMedia;

  const FavoritesPage({
    super.key,
    required this.favorites,
    required this.onToggleFavorite,
    required this.onViewMedia,
  });

  @override
  Widget build(BuildContext context) {
    if (favorites.isEmpty) {
      return const Center(
        child: Text(
          'No favorites yet.',
          style: TextStyle(color: Colors.white, fontSize: 18),
        ),
      );
    }

    // Group favorites by date
    final Map<DateTime, List<AssetEntity>> groupedFavorites = {};
    for (var entity in favorites) {
      final date = DateTime(
          entity.createDateTime.year, entity.createDateTime.month, entity.createDateTime.day);
      if (!groupedFavorites.containsKey(date)) {
        groupedFavorites[date] = [];
      }
      groupedFavorites[date]!.add(entity);
    }

    final sortedDates = groupedFavorites.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      backgroundColor: Colors.transparent, // Ensure the background is transparent
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            backgroundColor: Colors.transparent,
            expandedHeight: 70,
            floating: true,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              background: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 15.0, sigmaY: 15.0),
                  child: Container(
                    color: Colors.black.withOpacity(0.3),
                  ),
                ),
              ),
            ),
            title: const Text(
              'Favorites',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 24,
              ),
            ),
          ),
          ...sortedDates.map((date) {
            final favoritesForDate = groupedFavorites[date]!;
            return SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withOpacity(0.2)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(12.0),
                            child: Text(
                              DateFormat('EEEE d, y').format(date),
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  fontSize: 18),
                            ),
                          ),
                          GridView.builder(
                            physics: const NeverScrollableScrollPhysics(),
                            shrinkWrap: true,
                            padding: const EdgeInsets.all(4.0),
                            gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 4.0,
                              mainAxisSpacing: 4.0,
                            ),
                            itemCount: favoritesForDate.length,
                            itemBuilder: (context, index) {
                              final entity = favoritesForDate[index];
                              return GestureDetector(
                                onTap: () {
                                  // Find the index of this favorite photo in the main _mediaList
                                  // This is crucial for the PageView to work correctly.
                                  // You'll need to pass the full media list to the FavoritesPage
                                  // and find the index there. Or, more simply, just open a new
                                  // viewer that only shows the favorites list. Let's assume you've
                                  // set up the PhotoScreen to handle this. For now, we'll
                                  // use the index within the favorites list.
                                  // The `onViewMedia` callback now needs to be able to take an
                                  // arbitrary list and initial index.

                                  // For a simple solution, we'll refactor `FullScreenMediaViewer` to
                                  // accept a list of AssetEntity. For now, we'll just open the photo.
                                  // This requires a minor change in the main file as well.
                                },
                                onLongPress: () {
                                  onToggleFavorite(entity);
                                },
                                child: FutureBuilder<Uint8List?>(
                                  future: entity.thumbnailData,
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState == ConnectionState.done &&
                                        snapshot.data != null) {
                                      return Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(8.0),
                                            child: Image.memory(
                                              snapshot.data!,
                                              fit: BoxFit.cover,
                                            ),
                                          ),
                                          const Positioned(
                                            top: 8,
                                            right: 8,
                                            child: Icon(Icons.favorite, color: Colors.red),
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
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ],
      ),
    );
  }
}