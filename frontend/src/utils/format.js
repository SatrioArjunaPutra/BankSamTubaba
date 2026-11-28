export const formatRupiah = (n) => 'Rp ' + Number(n || 0).toLocaleString('id-ID', { maximumFractionDigits: 0 });

export const formatKg = (n) => Number(n || 0).toLocaleString('id-ID', { maximumFractionDigits: 2 }) + ' kg';

export const formatAngka = (n) => Number(n || 0).toLocaleString('id-ID');

export const formatTanggal = (iso) =>
  iso ? new Date(iso).toLocaleString('id-ID', { dateStyle: 'medium', timeStyle: 'short' }) : '-';

// 'YYYY-MM-DD' atau 'YYYY-MM' → label singkat sumbu grafik
export const labelPeriode = (p) => {
  const [y, m, d] = p.split('-').map(Number);
  const tgl = new Date(y, m - 1, d || 1);
  return d
    ? tgl.toLocaleDateString('id-ID', { day: 'numeric', month: 'short' })
    : tgl.toLocaleDateString('id-ID', { month: 'short', year: '2-digit' });
};

export const KATEGORI_BERITA = { berita: 'Berita', pengumuman: 'Pengumuman', kegiatan: 'Kegiatan' };

export const tanggalPanjang = (iso) =>
  iso ? new Date(iso).toLocaleDateString('id-ID', { day: 'numeric', month: 'long', year: 'numeric' }) : '-';

// Judul di alamat hanya pelengkap agar link mudah dibaca; artikel dicari lewat id-nya
export const urlBerita = (berita) => {
  const judul = berita.judul.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
  return `#/berita/${berita.id}-${judul}`;
};

// Inisial dua huruf dari nama: "Bentor Demo 1A" → "BD"; nama kosong → "?"
export const inisial = (nama) => {
  const kata = String(nama || '').trim().split(/\s+/).filter(Boolean);
  if (kata.length === 0) return '?';
  return (kata[0][0] + (kata[1]?.[0] ?? '')).toUpperCase();
};

// Durasi dalam jam (desimal) → "45 mnt", "7 jam 46 mnt", atau "5 jam"
export const formatDurasiJam = (jam) => {
  if (jam === null || jam === undefined || Number.isNaN(Number(jam))) return '-';
  const menitTotal = Math.round(Number(jam) * 60);
  if (menitTotal < 60) return `${menitTotal} mnt`;
  const j = Math.floor(menitTotal / 60);
  const m = menitTotal % 60;
  return m === 0 ? `${j} jam` : `${j} jam ${m} mnt`;
};
