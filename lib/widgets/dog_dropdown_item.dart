import 'package:flutter/material.dart';
import '../models/models.dart';

/// Opción visual de perro para los selectores de reportes.
class DogDropdownItem extends StatelessWidget {
  final Dog dog;
  const DogDropdownItem({super.key, required this.dog});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipOval(
          child: SizedBox(
            width: 38,
            height: 38,
            child: dog.photoUrl.trim().isEmpty
                ? _placeholder()
                : Image.network(
                    dog.photoUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _placeholder(),
                  ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            dog.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F2B48),
            ),
          ),
        ),
      ],
    );
  }

  Widget _placeholder() => Container(
        color: const Color(0xFFEAF0F8),
        alignment: Alignment.center,
        child: const Icon(Icons.pets, size: 20, color: Color(0xFF0D3B73)),
      );
}
