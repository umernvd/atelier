import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/brutalist_button.dart';

// --- DATA MODEL ---
class ClothingItem {
  final String id;
  final String name;
  final String imageUrl;
  final bool isNew;

  ClothingItem({
    required this.id,
    required this.name,
    required this.imageUrl,
    this.isNew = false,
  });
}

class ClosetScreen extends StatefulWidget {
  const ClosetScreen({super.key});

  @override
  State<ClosetScreen> createState() => _ClosetScreenState();
}

class _ClosetScreenState extends State<ClosetScreen> {
  // DUMMY DATA: Clear this list to see the Empty State!
  List<ClothingItem> inventory = [
    ClothingItem(
      id: 'WHT_01',
      name: 'Navy Kurta',
      imageUrl: 'https://picsum.photos/400/600?random=1',
      isNew: true,
    ),
    ClothingItem(
      id: 'BLK_05',
      name: 'Black Jeans',
      imageUrl: 'https://picsum.photos/400/600?random=2',
    ),
    ClothingItem(
      id: 'BEG_12',
      name: 'Beige Shalwar',
      imageUrl: 'https://picsum.photos/400/600?random=3',
    ),
    ClothingItem(
      id: 'WHT_04',
      name: 'White Oxford',
      imageUrl: 'https://picsum.photos/400/600?random=4',
    ),
  ];

  bool get isClosetEmpty => inventory.isEmpty;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(70),
        child: Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppTheme.ink, width: 3)),
            boxShadow: [BoxShadow(color: AppTheme.ink, offset: Offset(0, 4))],
          ),
          child: AppBar(
            backgroundColor: AppTheme.canvas,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.menu, color: AppTheme.ink, size: 32),
              onPressed: () {},
            ),
            title: Text(
              'ATELIER',
              style: GoogleFonts.spaceGrotesk(
                color: AppTheme.ink,
                fontWeight: FontWeight.w900,
                fontSize: 28,
                letterSpacing: -1.0,
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(
                  right: 16.0,
                  top: 12,
                  bottom: 12,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: AppTheme.ink, width: 2),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.wb_sunny,
                        color: AppTheme.primary,
                        size: 16,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '22°C',
                        style: GoogleFonts.spaceGrotesk(
                          color: AppTheme.ink,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: isClosetEmpty ? _buildEmptyState() : _buildPopulatedState(),
      floatingActionButton: isClosetEmpty
          ? null
          : FloatingActionButton(
              onPressed: () {
                // TODO: Navigate to Capture Route
              },
              backgroundColor: AppTheme.primary,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
                side: BorderSide(color: AppTheme.ink, width: 3),
              ),
              elevation:
                  0, // We use a custom container shadow trick usually, but this works for FAB
              child: const Icon(Icons.add, color: Colors.white, size: 32),
            ),
    );
  }

  // --- EMPTY STATE UI ---
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Container(
          padding: const EdgeInsets.all(32.0),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppTheme.ink, width: 3),
            boxShadow: const [
              BoxShadow(color: AppTheme.ink, offset: Offset(6, 6)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.checkroom, size: 64, color: AppTheme.ink),
              const SizedBox(height: 24),
              Text(
                'YOUR CLOSET IS EMPTY',
                textAlign: TextAlign.center,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'The AI stylist needs inventory. Snap a photo of your first clothing item to start building your digital wardrobe.',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  color: Colors.grey[700],
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),
              BrutalistButton(
                text: 'DIGITIZE ITEM',
                backgroundColor: AppTheme.primary,
                textColor: Colors.white,
                icon: Icons.camera_alt,
                onPressed: () {
                  // TODO: Navigate to Capture Route
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- POPULATED STATE UI ---
  Widget _buildPopulatedState() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Section
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CURRENT\nINVENTORY',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.ink,
                        height: 1.0,
                        letterSpacing: -1.0,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'SYSTEM LOG: ${inventory.length} ITEMS INDEXED',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink.withValues(alpha: 0.6),
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppTheme.secondary,
                  border: Border.all(color: AppTheme.ink, width: 3),
                  boxShadow: const [
                    BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
                  ],
                ),
                child: const Icon(Icons.filter_list, color: Colors.white),
              ),
            ],
          ),
        ),

        // Filter Tabs
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              _buildFilterTab('ALL', isActive: true),
              const SizedBox(width: 16),
              _buildFilterTab('TOPS', isActive: false),
              const SizedBox(width: 16),
              _buildFilterTab('BOTTOMS', isActive: false),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // The Grid
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(
              24,
              0,
              24,
              100,
            ), // padding bottom for FAB
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 0.6,
            ),
            itemCount: inventory.length,
            itemBuilder: (context, index) {
              final item = inventory[index];
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppTheme.ink, width: 3),
                  boxShadow: const [
                    BoxShadow(color: AppTheme.ink, offset: Offset(4, 4)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top Half: Image
                    Expanded(
                      flex: 3,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.network(
                            item.imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                Container(
                                  color: Colors.grey[200],
                                  child: const Icon(Icons.image_not_supported),
                                ),
                          ),
                          if (item.isNew)
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  border: Border.all(
                                    color: AppTheme.ink,
                                    width: 2,
                                  ),
                                ),
                                child: Text(
                                  'NEW',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: AppTheme.ink,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 3, thickness: 3, color: AppTheme.ink),
                    // Bottom Half: Details
                    Expanded(
                      flex: 2,
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              item.name.toUpperCase(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.ink,
                                height: 1.1,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.secondary,
                                border: Border.all(
                                  color: AppTheme.ink,
                                  width: 2,
                                ),
                              ),
                              child: Text(
                                item.id,
                                style: GoogleFonts.spaceGrotesk(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilterTab(String text, {required bool isActive}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      decoration: BoxDecoration(
        color: isActive ? AppTheme.primary : Colors.white,
        border: Border.all(color: AppTheme.ink, width: 3),
        boxShadow: const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))],
      ),
      child: Text(
        text,
        style: GoogleFonts.spaceGrotesk(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: isActive ? Colors.white : AppTheme.ink,
        ),
      ),
    );
  }
}
