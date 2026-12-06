import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/models/user_profile.dart';
import '../../core/providers/auth_providers.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/brutalist_button.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  String? _selectedGender;
  String? _selectedAgeBracket;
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

  Future<void> _saveAndContinue({bool skip = false}) async {
    if (_isSaving) return;

    setState(() => _isSaving = true);

    final profile = skip
        ? const UserProfile()
        : UserProfile(
            gender: _selectedGender,
            ageBracket: _selectedAgeBracket,
          );

    await ref.read(userProfileNotifierProvider.notifier).save(profile);

    if (!mounted) return;
    context.go('/closet');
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
                  boxShadow: isSelected
                      ? const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))]
                      : const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))],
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

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(userProfileProvider);

    return profileAsync.when(
      data: (profile) {
        // If profile already has minimal data, redirect to closet
        if (profile?.hasMinimalData == true) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) context.go('/closet');
          });
        }
        return _buildForm();
      },
      loading: () => _buildForm(),
      error: (_, _) => _buildForm(),
    );
  }

  Widget _buildForm() {
    return Scaffold(
      backgroundColor: AppTheme.canvas,
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'TELL US ABOUT YOU',
                    style: GoogleFonts.spaceGrotesk(
                      fontWeight: FontWeight.w900,
                      fontSize: 32,
                      color: AppTheme.ink,
                      letterSpacing: -1.0,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'This helps the AI stylist give you better advice.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      color: AppTheme.ink.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 40),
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
                  const SizedBox(height: 40),
                  BrutalistButton(
                    text: _isSaving ? 'SAVING...' : 'SKIP FOR NOW',
                    backgroundColor: _isSaving
                        ? AppTheme.secondary.withValues(alpha: 0.6)
                        : AppTheme.canvas,
                    textColor: AppTheme.ink,
                    onPressed: _isSaving ? () {} : () => _saveAndContinue(skip: true),
                    icon: null,
                  ),
                  const SizedBox(height: 16),
                  BrutalistButton(
                    text: _isSaving ? 'SAVING...' : 'CONTINUE',
                    backgroundColor: _isSaving
                        ? AppTheme.primary.withValues(alpha: 0.6)
                        : AppTheme.primary,
                    textColor: Colors.white,
                    onPressed: _isSaving ? () {} : () => _saveAndContinue(skip: false),
                    icon: Icons.arrow_forward,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}