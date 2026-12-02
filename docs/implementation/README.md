# Khawarizmi Management System — Implementation Notes

Dokumentasi ini adalah sumber utama untuk melacak audit, roadmap, checkpoint, keputusan arsitektur, dan hasil implementasi.

## Aturan kerja
- Seluruh revisi dalam rangkaian ini dilakukan pada branch `update-system`.
- Jangan mengubah `master` atau `development/finance-audit`.
- Jangan membuat branch baru tanpa permintaan.
- Audit mendahului perubahan fitur.
- Setiap checkpoint harus mencatat ruang lingkup, bukti, hasil pengujian, perubahan database, dan commit SHA.
- Status: NOT STARTED, IN PROGRESS, BLOCKED, PASSED, FAILED.
- PASSED hanya jika kriteria checkpoint terpenuhi dan commit sudah tercatat.
- Temuan dari source code dibedakan dari hal yang perlu diverifikasi di Supabase/Vercel aktif.

## Dokumen
- [Roadmap](./ROADMAP.md)
- [Checkpoint tracker](./CHECKPOINTS.md)
- [Audit Phase 0](./PHASE-0-AUDIT.md)

## Current baseline
- Repository: `vivobook244/khawarizmi_management_system_v1`
- Working branch: `update-system`
- Baseline commit: `cade6c6aeeeeef8ff5084c547cffadf9860784ba`
- Stack: Vite, React 18, JavaScript, Supabase.
