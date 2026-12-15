import 'package:material_ui/material_ui.dart';

/// Definisi template halaman siap pakai di Notify.
class PageTemplate {
  const PageTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.defaultPageTitle,
    required this.markdownContent,
  });

  final String id;
  final String name;
  final String description;
  final IconData icon;
  final String defaultPageTitle;
  final String markdownContent;
}

/// Katalog template bawaan ala AppFlowy untuk mulai menulis lebih cepat.
class PageTemplateCatalog {
  const PageTemplateCatalog._();

  static const List<PageTemplate> templates = [
    PageTemplate(
      id: 'meeting_notes',
      name: 'Catatan Rapat',
      description: 'Agenda, peserta, ringkasan diskusi, dan action items',
      icon: Icons.groups_outlined,
      defaultPageTitle: 'Catatan Rapat',
      markdownContent: '''
# Catatan Rapat

**Tanggal:** Hari ini
**Peserta:** -

## Agenda
- Pembukaan & pembaruan progres
- Pembahasan topik utama
- Langkah selanjutnya

## Action Items
- [ ] Tindak lanjuti hasil rapat
- [ ] Bagikan ringkasan ke tim
''',
    ),
    PageTemplate(
      id: 'project_brief',
      name: 'Brief Proyek',
      description: 'Latar belakang, tujuan, ruang lingkup, dan milestone',
      icon: Icons.rocket_launch_outlined,
      defaultPageTitle: 'Brief Proyek',
      markdownContent: '''
# Brief Proyek

## Ringkasan
Jelaskan masalah yang ingin diselesaikan dan konteks utamanya.

## Tujuan Utama
- Sasaran 1
- Sasaran 2

## Milestone
- [ ] Riset & desain awal
- [ ] Implementasi inti
- [ ] Uji coba & rilis
''',
    ),
    PageTemplate(
      id: 'weekly_review',
      name: 'Review Mingguan',
      description: 'Refleksi pencapaian, kendala, dan prioritas minggu depan',
      icon: Icons.calendar_view_week_outlined,
      defaultPageTitle: 'Review Mingguan',
      markdownContent: '''
# Review Mingguan

## Pencapaian Minggu Ini
- Hal yang berhasil diselesaikan

## Kendala & Pelajaran
- Catatan evaluasi dan hal yang perlu diperbaiki

## Fokus Minggu Depan
- [ ] Prioritas utama 1
- [ ] Prioritas utama 2
''',
    ),
    PageTemplate(
      id: 'task_checklist',
      name: 'Daftar Tugas Harian',
      description: 'Checklist prioritas harian dan catatan cepat',
      icon: Icons.checklist_outlined,
      defaultPageTitle: 'Daftar Tugas',
      markdownContent: '''
# Daftar Tugas

## Prioritas Utama
- [ ] Selesaikan pekerjaan paling penting
- [ ] Review pesan & pembaruan tim

## Catatan Tambahan
Tulis ide atau pengingat singkat di sini.
''',
    ),
  ];
}
