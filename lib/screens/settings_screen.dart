import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/models.dart';
import '../services/ai_avatar_service.dart';
import '../services/auth_service.dart';
import '../services/avatar_service.dart';
import '../services/data_service.dart';
import 'access_control_screen.dart';

class SettingsScreen extends StatefulWidget {
  final AppUser user;
  const SettingsScreen({super.key, required this.user});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const List<String> _styles = AvatarService.userStyles;

  final ImagePicker _picker = ImagePicker();

  late String _style;
  late String _seed;
  Uint8List? _avatarBytes;
  String? _avatarUrl;
  bool _savingAvatar = false;
  bool _avatarImageError = false;

  String get _userKey {
    final authUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (authUid.isNotEmpty) return authUid;
    if (widget.user.email.isNotEmpty) return widget.user.email;
    return widget.user.name;
  }

  @override
  void initState() {
    super.initState();
    _style = AvatarService.defaultUserStyle;
    _seed = _userKey;
    _loadSavedAvatar();
  }

  String _dicebearUrl(String style, String seed, {int size = 160}) =>
      AvatarService.userAvatarUrl(seed: seed, style: style, size: size);

  Future<void> _loadSavedAvatar() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return;
    try {
      final doc =
          await FirebaseFirestore.instance.collection('usuarios').doc(uid).get();
      final data = doc.data();
      if (data != null && mounted) {
        final savedStyle = data['avatarStyle'] as String?;
        final savedSeed = data['avatarSeed'] as String?;
        final savedBase64 = data['avatarBase64'] as String?;
        final savedUrl = data['avatarUrl'] as String?;

        Uint8List? decodedBytes;
        if (savedBase64 != null && savedBase64.isNotEmpty) {
          try {
            decodedBytes = base64Decode(savedBase64);
          } catch (_) {
            decodedBytes = null;
          }
        }

        setState(() {
          _avatarImageError = false;
          if (savedStyle != null && _styles.contains(savedStyle)) {
            _style = savedStyle;
          }
          if (savedSeed != null && savedSeed.isNotEmpty) {
            _seed = savedSeed;
          }
          _avatarUrl =
              savedUrl != null && savedUrl.isNotEmpty ? savedUrl : null;
          if (decodedBytes != null && decodedBytes.isNotEmpty) {
            _avatarBytes = decodedBytes;
          } else {
            _avatarBytes = null;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _persistDicebearAvatar(String newStyle, String newSeed) async {
    setState(() {
      _style = newStyle;
      _seed = newSeed;
      _avatarBytes = null;
      _avatarUrl = null;
      _avatarImageError = false;
      _savingAvatar = true;
    });

    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('usuarios')
            .doc(uid)
            .set(
          {
            'avatarType': 'dicebear',
            'avatarStyle': newStyle,
            'avatarSeed': newSeed,
            'avatarBase64': FieldValue.delete(),
            'avatarUrl': FieldValue.delete(),
          },
          SetOptions(merge: true),
        );
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('No se pudo guardar el avatar: $e')),
          );
        }
      }
    }

    if (mounted) {
      setState(() => _savingAvatar = false);
    }
  }

  Future<void> _pickAndPersistPhoto() async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;

      // Firestore tiene límite de ~1 MB por documento; cuidamos el tamaño del base64.
      if (bytes.length > 700000) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('La imagen es muy pesada. Elige una más ligera.'),
            ),
          );
        }
        return;
      }

      final encoded = base64Encode(bytes);
      setState(() {
        _avatarBytes = bytes;
        _avatarUrl = null;
        _avatarImageError = false;
        _savingAvatar = true;
      });

      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      if (uid.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('usuarios')
            .doc(uid)
            .set(
          {
            'avatarType': 'photo',
            'avatarBase64': encoded,
            'avatarUrl': FieldValue.delete(),
          },
          SetOptions(merge: true),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo subir la foto: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _savingAvatar = false);
      }
    }
  }

  ImageProvider _currentAvatarImage({
    String? tempStyle,
    String? tempSeed,
    Uint8List? tempBytes,
    String? tempUrl,
    bool ignoreSavedCustom = false,
    int size = 160,
  }) {
    if (tempBytes != null && tempBytes.isNotEmpty) {
      return MemoryImage(tempBytes);
    }
    if (tempUrl != null && tempUrl.isNotEmpty) {
      return NetworkImage(tempUrl);
    }
    if (!ignoreSavedCustom &&
        _avatarBytes != null &&
        _avatarBytes!.isNotEmpty) {
      return MemoryImage(_avatarBytes!);
    }
    if (!ignoreSavedCustom && _avatarUrl != null && _avatarUrl!.isNotEmpty) {
      return NetworkImage(_avatarUrl!);
    }
    return NetworkImage(
      _dicebearUrl(tempStyle ?? _style, tempSeed ?? _seed, size: size),
    );
  }

  void _openAvatarPicker() {
    String tempStyle = _style;
    String tempSeed = _seed;
    Uint8List? tempBytes = _avatarBytes;
    String? tempUrl = _avatarUrl;
    bool tempIsAi = false;
    bool generatingAi = false;
    String? modalError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                24 + MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Personalizar avatar',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0B2545),
                    ),
                  ),
                  const SizedBox(height: 16),
                  CircleAvatar(
                    radius: 48,
                    backgroundColor: const Color(0xFFEBF3FF),
                    backgroundImage: generatingAi
                        ? null
                        : _currentAvatarImage(
                            tempStyle: tempStyle,
                            tempSeed: tempSeed,
                            tempBytes: tempBytes,
                            tempUrl: tempUrl,
                            ignoreSavedCustom: true,
                            size: 200,
                          ),
                    child: generatingAi
                        ? const CircularProgressIndicator()
                        : null,
                  ),
                  if (generatingAi)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Creando tu avatar con IA… puede tardar hasta un minuto.',
                        style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    ),
                  if (modalError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Text(
                          modalError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFB91C1C),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          setModalState(() {
                            tempBytes = null;
                            tempUrl = null;
                            tempIsAi = false;
                            modalError = null;
                            tempSeed = '${_userKey}_${Random().nextInt(999999)}';
                          });
                        },
                        icon: const Icon(Icons.shuffle_rounded, size: 18),
                        label: const Text('Generar variación'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0F3E7D),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await _picker.pickImage(
                            source: ImageSource.gallery,
                            maxWidth: 512,
                            maxHeight: 512,
                            imageQuality: 80,
                          );
                          if (picked == null) return;
                          final bytes = await picked.readAsBytes();
                          if (bytes.isEmpty) return;
                          if (bytes.length > 700000) {
                            if (context.mounted) {
                              setModalState(() {
                                modalError =
                                    'La imagen es muy pesada. Elige una más ligera.';
                              });
                            }
                            return;
                          }
                          setModalState(() {
                            tempBytes = bytes;
                            tempUrl = null;
                            tempIsAi = false;
                            modalError = null;
                          });
                        },
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('Subir foto'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0F3E7D),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      // Envía la foto al generador de avatares de Cloudflare AI.
                      FilledButton.tonalIcon(
                        onPressed: generatingAi
                            ? null
                            : () async {
                                final picked = await _picker.pickImage(
                                  source: ImageSource.gallery,
                                  maxWidth: 1024,
                                  maxHeight: 1024,
                                  imageQuality: 85,
                                );
                                if (picked == null) return;
                                final photo = await picked.readAsBytes();
                                if (photo.isEmpty) return;
                                setModalState(() {
                                  generatingAi = true;
                                  modalError = null;
                                });
                                try {
                                  final avatar =
                                      await AiAvatarService.avatarFromPhoto(
                                          photo);
                                  if (avatar.length > 3500000) {
                                    throw const AiAvatarException(
                                        'El avatar generado es muy pesado. Intenta de nuevo.');
                                  }
                                  setModalState(() {
                                    tempBytes = avatar;
                                    tempUrl = null;
                                    tempIsAi = true;
                                    modalError = null;
                                  });
                                } catch (e) {
                                  if (context.mounted) {
                                    setModalState(() => modalError = '$e');
                                  }
                                } finally {
                                  if (context.mounted) {
                                    setModalState(() => generatingAi = false);
                                  }
                                }
                              },
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: const Text('Crear avatar con IA'),
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Estilo',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 84,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _styles.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 14),
                      itemBuilder: (context, index) {
                        final style = _styles[index];
                        final selected = tempBytes == null &&
                            tempUrl == null &&
                            style == tempStyle;
                        final itemUrl =
                            _dicebearUrl(style, tempSeed, size: 120);

                        return GestureDetector(
                          onTap: () => setModalState(() {
                            tempBytes = null;
                            tempUrl = null;
                            tempIsAi = false;
                            modalError = null;
                            tempStyle = style;
                          }),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selected
                                        ? const Color(0xFF0F3E7D)
                                        : const Color(0xFFE2E8F0),
                                    width: selected ? 2.5 : 1.5,
                                  ),
                                ),
                                child: CircleAvatar(
                                  radius: 26,
                                  backgroundColor: const Color(0xFFF8FAFC),
                                  backgroundImage: NetworkImage(itemUrl),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                AvatarService.userStyleLabel(style),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected
                                      ? const Color(0xFF0F3E7D)
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0F3E7D),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: generatingAi
                          ? null
                          : () async {
                        // Se toma el messenger de la pantalla (no del modal)
                        // antes de cerrar el modal y de esperar a Firestore.
                        final messenger = ScaffoldMessenger.of(this.context);
                        Navigator.pop(modalContext);
                        if (tempBytes != null) {
                          setState(() {
                            _avatarBytes = tempBytes;
                            _avatarUrl = null;
                            _avatarImageError = false;
                            _savingAvatar = true;
                          });
                          final uid =
                              FirebaseAuth.instance.currentUser?.uid ?? '';
                          if (uid.isNotEmpty) {
                            try {
                              if (tempBytes!.length <= 700000) {
                                final encoded = base64Encode(tempBytes!);
                                await FirebaseFirestore.instance
                                    .collection('usuarios')
                                    .doc(uid)
                                    .set(
                                  {
                                    'avatarType': tempIsAi ? 'ai' : 'photo',
                                    'avatarBase64': encoded,
                                    'avatarUrl': FieldValue.delete(),
                                  },
                                  SetOptions(merge: true),
                                );
                              } else {
                                final uploadedUrl =
                                    await DataService.uploadPhoto(
                                  tempBytes!,
                                  'avatares_ia',
                                  filename:
                                      'user_${uid}_${DateTime.now().millisecondsSinceEpoch}.png',
                                );
                                await FirebaseFirestore.instance
                                    .collection('usuarios')
                                    .doc(uid)
                                    .set(
                                  {
                                    'avatarType': tempIsAi ? 'ai' : 'photo',
                                    'avatarUrl': uploadedUrl,
                                    'avatarBase64': FieldValue.delete(),
                                  },
                                  SetOptions(merge: true),
                                );
                                if (mounted) {
                                  setState(() {
                                    _avatarUrl = uploadedUrl;
                                    _avatarBytes = null;
                                  });
                                }
                              }
                            } catch (e) {
                              if (mounted) {
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'No se pudo guardar la foto: $e',
                                    ),
                                  ),
                                );
                              }
                            }
                          }
                          if (mounted) setState(() => _savingAvatar = false);
                        } else if (tempUrl == null || tempUrl!.isEmpty) {
                          _persistDicebearAvatar(tempStyle, tempSeed);
                        }
                      },
                      child: const Text(
                        'Guardar avatar',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final fallbackLetter =
        widget.user.name.isNotEmpty ? widget.user.name[0].toUpperCase() : 'U';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 40),
      children: [
        const SizedBox(height: 10),
        Center(
          child: Column(
            children: [
              GestureDetector(
                onTap: _openAvatarPicker,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 44,
                      backgroundColor: const Color(0xFF0F3E7D),
                      backgroundImage: _avatarImageError
                          ? null
                          : _currentAvatarImage(size: 160),
                      onBackgroundImageError: _avatarImageError
                          ? null
                          : (_, __) {
                              if (!mounted || _avatarImageError) return;
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted && !_avatarImageError) {
                                  setState(() => _avatarImageError = true);
                                }
                              });
                            },
                      child: _savingAvatar
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : _avatarImageError
                              ? Text(
                                  fallbackLetter,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              : null,
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0B2545),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.edit_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.user.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: Color(0xFF0B2545),
                ),
              ),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  TextButton(
                    onPressed: _openAvatarPicker,
                    child: const Text(
                      'Personalizar avatar',
                      style: TextStyle(
                        color: Color(0xFF0F3E7D),
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pickAndPersistPhoto,
                    icon: const Icon(Icons.upload_rounded, size: 16),
                    label: const Text(
                      'Subir foto',
                      style: TextStyle(
                        color: Color(0xFF1E5BB0),
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Material(
            color: Colors.transparent,
            child: Column(
              children: [
                const _SettingToggleTile(
                  icon: Icons.location_on_outlined,
                  title: 'Usar mi ubicación',
                  initialValue: true,
                ),
                const Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: Color(0xFFF1F5F9),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.badge_outlined,
                    color: Color(0xFF0F3E7D),
                    size: 22,
                  ),
                  title: const Text(
                    'Información de la cuenta',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: Color(0xFF0B2545),
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFF94A3B8),
                  ),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(18),
                    ),
                  ),
                  // Muestra los datos de la cuenta ESPOCH con la que entró.
                  onTap: () => _showAccountInfo(context, widget.user),
                ),
                if (widget.user.isStaff) ...[
                  const Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: Color(0xFFF1F5F9),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.admin_panel_settings_outlined,
                      color: Color(0xFF0F3E7D),
                      size: 22,
                    ),
                    title: const Text(
                      'Control de accesos',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: Color(0xFF0B2545),
                      ),
                    ),
                    subtitle: const Text('Cambiar estudiantes y personal'),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: Color(0xFF94A3B8),
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AccessControlScreen(user: widget.user),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFDC2626),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: () {
            Navigator.of(context).popUntil((route) => route.isFirst);
            AuthService.logout();
          },
          icon: const Icon(Icons.logout_rounded),
          label: const Text(
            'Cerrar sesión',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------------------
  // INFORMACIÓN DE LA CUENTA
  // La cuenta es la institucional de la ESPOCH, así que aquí solo se muestran
  // sus datos. La contraseña se gestiona en la página oficial de la ESPOCH.
  // --------------------------------------------------------------------------
  void _showAccountInfo(BuildContext context, AppUser user) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Información de la cuenta',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0B2545),
                ),
              ),
              const SizedBox(height: 14),
              _accountRow(Icons.person_outline, 'Nombre', user.name),
              _accountRow(Icons.mail_outline, 'Correo', user.email),
              _accountRow(Icons.verified_user_outlined, 'Rol',
                  user.isStaff ? 'Personal' : 'Estudiante'),
              _accountRow(Icons.school_outlined, 'Tipo de cuenta',
                  'Institucional ESPOCH'),
              const SizedBox(height: 10),
              const Text(
                'Ingresas con tu cuenta de la ESPOCH (la misma de Yankay). '
                'Tu contraseña se administra en el Sistema de Autenticación '
                'ESPOCH, no en PawTrack.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF64748B),
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _accountRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 20, color: const Color(0xFF0F3E7D)),
          const SizedBox(width: 12),
          Text(
            '$label: ',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: Color(0xFF0B2545),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: const TextStyle(color: Color(0xFF334155)),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingToggleTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final bool initialValue;
  const _SettingToggleTile({
    required this.icon,
    required this.title,
    required this.initialValue,
  });
  @override
  State<_SettingToggleTile> createState() => _SettingToggleTileState();
}

class _SettingToggleTileState extends State<_SettingToggleTile> {
  late bool _value;
  @override
  void initState() {
    super.initState();
    _value = widget.initialValue;
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      secondary: Icon(widget.icon, color: const Color(0xFF0F3E7D), size: 22),
      title: Text(
        widget.title,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
          color: Color(0xFF0B2545),
        ),
      ),
      value: _value,
      activeTrackColor: const Color(0xFF0D3B73),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      onChanged: (v) => setState(() => _value = v),
    );
  }
}
