import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/models/user_profile.dart';
import '../../core/providers/auth_providers.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/brutalist_button.dart';

class ProfileEditScreen extends ConsumerStatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  String? _selectedGender;
  String? _selectedAgeBracket;
  final _heightController = TextEditingController();
  String? _selectedBodyType;
  String? _selectedStylePreference;
  bool _isSaving = false;

  static const _genderOptions = [
    ('MALE', 'male'),
    ('FEMALE', 'female'),
    ('NON-BINARY', 'non_binary'),
    ('PREFER NOT TO SAY', 'prefer_not_to_say'),
  ];

  static const _ageOptions = [
    ('18–24', '18-24'),
    ('25–34', '25-34'),
    ('35–44', '35-44'),
    ('45+', '45+'),
  ];

  static const _bodyTypeOptions = [
    ('HOURGLASS', 'hourglass'),
    ('PEAR', 'pear'),
    ('APPLE', 'apple'),
    ('RECTANGLE', 'rectangle'),
    ('INVERTED TRIANGLE', 'inverted_triangle'),
  ];

  static const _styleOptions = [
    ('MINIMAL', 'minimal'),
    ('STREETWEAR', 'streetwear'),
    ('FORMAL', 'formal'),
    ('CASUAL', 'casual'),
    ('TRENDY', 'trendy'),
  ];

  @override
  void initState() {
    super.initState();
    _loadExistingProfile();
  }

  Future<void> _loadExistingProfile() async {
    final profile = await ref.read(userProfileProvider.future);
    if (profile != null && mounted) {
      setState(() {
        _selectedGender = profile.gender;
        _selectedAgeBracket = profile.ageBracket;
        _heightController.text = profile.heightCm ?? '';
        _selectedBodyType = profile.bodyType;
        _selectedStylePreference = profile.stylePreference;
      });
    }
  }

  @override
  void dispose() {
    _heightController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;

    setState(() => _isSaving = true);

    final profile = UserProfile(
      gender: _selectedGender,
      ageBracket: _selectedAgeBracket,
      heightCm: _heightController.text.isEmpty ? null : _heightController.text,
      bodyType: _selectedBodyType,
      stylePreference: _selectedStylePreference,
    );

    await ref.read(userProfileNotifierProvider.notifier).save(profile);

    if (!mounted) return;
    setState(() => _isSaving = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Profile saved'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.primary,
      ),
    );
  }

  Widget _buildChipRow({
    required String label,
    required List<(String, String)> options,
    required String? selectedValue,
    required ValueChanged<String> onSelected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: AppTheme.ink.withValues(alpha: 0.6),
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: options.map((option) {
            final (display, value) = option;
            final isSelected = selectedValue == value;
            return GestureDetector(
              onTap: () => onSelected(value),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: isSelected ? AppTheme.primary : Colors.white,
                  border: Border.all(color: AppTheme.ink, width: 3),
                  boxShadow: const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))],
                ),
                child: Text(
                  display,
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : AppTheme.ink,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: AppTheme.ink.withValues(alpha: 0.6),
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.ink, width: 3),
            boxShadow: const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))],
          ),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.ink,
            ),
            decoration: InputDecoration(
              hintText: label,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'EDIT PROFILE',
                style: GoogleFonts.spaceGrotesk(
                  fontWeight: FontWeight.w900,
                  fontSize: 32,
                  color: AppTheme.ink,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'All fields are optional. Update any time.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: AppTheme.ink.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 32),
              _buildChipRow(
                label: 'GENDER',
                options: _genderOptions,
                selectedValue: _selectedGender,
                onSelected: (value) => setState(() => _selectedGender = value),
              ),
              const SizedBox(height: 24),
              _buildChipRow(
                label: 'AGE BRACKET',
                options: _ageOptions,
                selectedValue: _selectedAgeBracket,
                onSelected: (value) => setState(() => _selectedAgeBracket = value),
              ),
              const SizedBox(height: 24),
              _buildTextField(
                label: 'HEIGHT (CM)',
                controller: _heightController,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 24),
              _buildChipRow(
                label: 'BODY TYPE',
                options: _bodyTypeOptions,
                selectedValue: _selectedBodyType,
                onSelected: (value) => setState(() => _selectedBodyType = value),
              ),
              const SizedBox(height: 24),
              _buildChipRow(
                label: 'STYLE PREFERENCE',
                options: _styleOptions,
                selectedValue: _selectedStylePreference,
                onSelected: (value) => setState(() => _selectedStylePreference = value),
              ),
              const SizedBox(height: 40),
              BrutalistButton(
                text: _isSaving ? 'SAVING...' : 'SAVE CHANGES',
                backgroundColor: _isSaving
                    ? AppTheme.primary.withValues(alpha: 0.6)
                    : AppTheme.primary,
                textColor: Colors.white,
                icon: _isSaving ? null : Icons.check,
                onPressed: _isSaving ? () {} : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}