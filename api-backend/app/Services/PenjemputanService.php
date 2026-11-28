<?php

namespace App\Services;

use App\Enums\AlasanKendala;
use App\Enums\StatusArmada;
use App\Enums\StatusPenjemputan;
use App\Models\Armada;
use App\Models\Penjemputan;
use App\Models\User;
use App\Support\GambarAman;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\ValidationException;
use Throwable;

/**
 * State machine penjemputan (lihat StatusPenjemputan::bolehMenjadi).
 * Setiap perubahan status mengunci baris agar dua aksi bersamaan tidak
 * melompati urutan. Transisi tidak sah → 422.
 */
class PenjemputanService
{
    /** Permintaan yang belum dijalankan bentor (diajukan/dijadwalkan) per warga per bank sampah. */
    public const MAKS_JEMPUT_MENUNGGU = 3;

    public function __construct(private PemberitahuanService $pemberitahuan) {}

    /**
     * Foto dibersihkan dari EXIF/GPS (GambarAman) sebelum disimpan.
     *
     * @param  array<string, mixed>  $data
     */
    public function ajukan(User $warga, array $data, ?UploadedFile $foto = null): Penjemputan
    {
        return DB::transaction(function () use ($warga, $data, $foto) {
            // Kunci baris warga agar dua pengajuan bersamaan tidak melewati batas
            User::whereKey($warga->id)->lockForUpdate()->first();

            $menunggu = Penjemputan::where('warga_id', $warga->id)
                ->where('bank_sampah_id', $data['bank_sampah_id'])
                ->whereIn('status', [StatusPenjemputan::Diajukan->value, StatusPenjemputan::Dijadwalkan->value])
                ->count();

            if ($menunggu >= self::MAKS_JEMPUT_MENUNGGU) {
                throw ValidationException::withMessages([
                    'bank_sampah_id' => 'Masih ada '.self::MAKS_JEMPUT_MENUNGGU.' permintaan jemput yang berjalan di bank sampah ini.',
                ]);
            }

            $penjemputan = new Penjemputan($data);
            $penjemputan->warga_id = $warga->id;
            $penjemputan->status = StatusPenjemputan::Diajukan;
            $penjemputan->foto_path = $foto ? GambarAman::simpan($foto, 'penjemputan') : null;

            try {
                $penjemputan->save();
            } catch (Throwable $e) {
                if ($penjemputan->foto_path) {
                    Storage::disk(config('filesystems.upload_disk'))->delete($penjemputan->foto_path);
                }

                throw $e;
            }

            $this->pemberitahuan->jemputDiajukan($penjemputan);

            return $penjemputan->refresh();
        });
    }

    public function jadwalkan(Penjemputan $penjemputan, int $armadaId, string $jadwalAt): Penjemputan
    {
        return DB::transaction(function () use ($penjemputan, $armadaId, $jadwalAt) {
            $p = $this->kunci($penjemputan, StatusPenjemputan::Dijadwalkan);
            $armada = $this->armadaSah($p, $armadaId);

            $p->armada_id = $armada->id;
            $p->jadwal_at = $jadwalAt;
            $p->status = StatusPenjemputan::Dijadwalkan;
            $p->dijadwalkan_at = now();
            $p->save();

            $this->pemberitahuan->jemputDijadwalkan($p, $armada);

            return $p;
        });
    }

    /**
     * Ganti bentor atau waktu sebelum bentor berangkat. Bentor lama dikabari
     * bila tugasnya berpindah.
     */
    public function jadwalUlang(Penjemputan $penjemputan, int $armadaId, string $jadwalAt): Penjemputan
    {
        return DB::transaction(function () use ($penjemputan, $armadaId, $jadwalAt) {
            $p = $this->kunciStatus($penjemputan, [StatusPenjemputan::Dijadwalkan], 'Hanya penjemputan yang belum berangkat yang bisa dijadwalkan ulang.');
            $armada = $this->armadaSah($p, $armadaId);
            $armadaLama = $p->armada_id !== null && (int) $p->armada_id !== $armada->id ? Armada::find($p->armada_id) : null;

            $p->armada_id = $armada->id;
            $p->jadwal_at = $jadwalAt;
            $p->dijadwalkan_at = now();
            // Bentor baru harus menerima tugas ini sendiri
            if ($armadaLama) {
                $p->diterima_at = null;
            }
            $p->save();

            $this->pemberitahuan->jemputDijadwalkan($p, $armada);
            if ($armadaLama?->driver_id) {
                $this->pemberitahuan->tugasDialihkan($p, (int) $armadaLama->driver_id);
            }

            return $p;
        });
    }

    /** Bank sampah membatalkan penjemputan yang sudah dijadwalkan, dengan alasan untuk warga. */
    public function batalkanOlehBank(Penjemputan $penjemputan, string $alasan): Penjemputan
    {
        return DB::transaction(function () use ($penjemputan, $alasan) {
            $p = $this->kunciStatus($penjemputan, [StatusPenjemputan::Dijadwalkan], 'Hanya penjemputan yang belum berangkat yang bisa dibatalkan.');
            $p->status = StatusPenjemputan::Ditolak;
            $p->alasan_tolak = $alasan;
            $p->save();

            $this->pemberitahuan->jemputDitolak($p);
            $driverId = $p->armada?->driver_id;
            if ($driverId) {
                $this->pemberitahuan->tugasDibatalkan($p, (int) $driverId);
            }

            return $p;
        });
    }

    /**
     * Bentor tidak bisa menyelesaikan penjemputan (warga tidak ada, alamat tidak
     * ditemukan, dan lain-lain). Penjemputan kembali diajukan agar bank sampah
     * menjadwalkan ulang; armada kembali siaga. Bentor tetap online, jadi
     * posisinya tetap terlihat oleh bank sampah (warga hanya saat menuju).
     */
    public function laporKendala(Penjemputan $penjemputan, AlasanKendala $alasan, ?string $catatan, User $bentor): Penjemputan
    {
        return DB::transaction(function () use ($penjemputan, $alasan, $catatan, $bentor) {
            $p = $this->kunciStatus(
                $penjemputan,
                [StatusPenjemputan::Dijadwalkan, StatusPenjemputan::Menuju],
                'Kendala hanya bisa dilaporkan sebelum sampah diambil.',
            );
            $armadaId = $p->armada_id;

            $p->forceFill([
                'status' => StatusPenjemputan::Diajukan,
                'armada_id' => null,
                'jadwal_at' => null,
                'dijadwalkan_at' => null,
                'diterima_at' => null,
                'sampai_at' => null,
                'kendala_alasan' => $alasan,
                'kendala_catatan' => $catatan,
                'kendala_at' => now(),
            ])->save();

            $masihJalan = Penjemputan::where('armada_id', $armadaId)
                ->whereIn('status', [StatusPenjemputan::Menuju->value, StatusPenjemputan::Diambil->value])
                ->exists();
            $armada = Armada::find($armadaId);
            if ($armada && ! $masihJalan && $armada->status === StatusArmada::Bertugas) {
                $armada->update(['status' => StatusArmada::Siaga]);
            }

            $this->pemberitahuan->kendalaJemput($p, $bentor);

            return $p;
        });
    }

    public function tolak(Penjemputan $penjemputan, string $alasan): Penjemputan
    {
        return DB::transaction(function () use ($penjemputan, $alasan) {
            $p = $this->kunci($penjemputan, StatusPenjemputan::Ditolak);
            $p->status = StatusPenjemputan::Ditolak;
            $p->alasan_tolak = $alasan;
            $p->save();

            $this->pemberitahuan->jemputDitolak($p);

            return $p;
        });
    }

    public function batal(Penjemputan $penjemputan): Penjemputan
    {
        return DB::transaction(function () use ($penjemputan) {
            $p = $this->kunci($penjemputan, StatusPenjemputan::Dibatalkan);
            $p->status = StatusPenjemputan::Dibatalkan;
            $p->save();

            return $p;
        });
    }

    /**
     * Bentor menerima tugas yang ditugaskan bank sampah, seperti driver menerima
     * order. Mengulang tidak mengubah waktu terima; warga dikabari sekali.
     */
    public function terima(Penjemputan $penjemputan): Penjemputan
    {
        return DB::transaction(function () use ($penjemputan) {
            $p = $this->kunciStatus($penjemputan, [StatusPenjemputan::Dijadwalkan, StatusPenjemputan::Menuju], 'Hanya tugas yang belum diambil yang bisa diterima.');
            if ($p->diterima_at === null) {
                $p->diterima_at = now();
                $p->save();
                $this->pemberitahuan->tugasDiterima($p);
            }

            return $p;
        });
    }

    /**
     * Bentor sampai di lokasi warga, seperti driver yang sudah tiba. Hanya saat
     * menuju; mengulang tidak mengubah waktu sampai dan warga dikabari sekali.
     */
    public function tandaiSampai(Penjemputan $penjemputan): Penjemputan
    {
        return DB::transaction(function () use ($penjemputan) {
            $p = $this->kunciStatus($penjemputan, [StatusPenjemputan::Menuju], 'Tandai sampai hanya bisa saat kamu sedang menuju lokasi warga.');
            if ($p->sampai_at === null) {
                $p->sampai_at = now();
                $p->save();
                $this->pemberitahuan->bentorSampai($p);
            }

            return $p;
        });
    }

    /**
     * Bentor: menuju (armada jadi bertugas) atau diambil, dengan foto bukti
     * opsional saat sampah diambil.
     */
    public function ubahOlehBentor(Penjemputan $penjemputan, StatusPenjemputan $tujuan, ?UploadedFile $fotoBukti = null): Penjemputan
    {
        return DB::transaction(function () use ($penjemputan, $tujuan, $fotoBukti) {
            $p = $this->kunci($penjemputan, $tujuan);
            $p->status = $tujuan;
            // Berangkat menjemput berarti tugas sudah diterima
            $p->diterima_at ??= now();

            if ($tujuan === StatusPenjemputan::Diambil) {
                $p->diambil_at = now();
                // Disimpan setelah transisi dinyatakan sah agar tidak ada foto yatim
                if ($fotoBukti) {
                    $p->foto_bukti_path = GambarAman::simpan($fotoBukti, 'bukti-jemput', 'foto_bukti');
                }
            }

            try {
                $p->save();
            } catch (Throwable $e) {
                if ($p->foto_bukti_path) {
                    Storage::disk(config('filesystems.upload_disk'))->delete($p->foto_bukti_path);
                }

                throw $e;
            }

            // Warga hanya melihat lokasi bentor selama status menuju; setelah diambil
            // posisinya tetap untuk peta armada bank sampah selama bentor online
            if ($tujuan === StatusPenjemputan::Menuju) {
                Armada::whereKey($p->armada_id)->update(['status' => StatusArmada::Bertugas->value]);
                $this->pemberitahuan->bentorMenuju($p);
            } else {
                $this->pemberitahuan->sampahDiambil($p);
            }

            return $p;
        });
    }

    /**
     * Dipanggil SetoranService di dalam transaksinya saat setoran hasil
     * jemput dicatat. Armada kembali siaga jika tidak ada tugas lain berjalan.
     */
    public function selesaikan(Penjemputan $penjemputan): Penjemputan
    {
        $p = $this->kunci($penjemputan, StatusPenjemputan::Selesai);
        $p->status = StatusPenjemputan::Selesai;
        $p->selesai_at = now();
        $p->save();

        $masihBertugas = Penjemputan::where('armada_id', $p->armada_id)
            ->whereIn('status', [StatusPenjemputan::Menuju->value, StatusPenjemputan::Diambil->value])
            ->exists();

        if (! $masihBertugas) {
            Armada::whereKey($p->armada_id)
                ->where('status', StatusArmada::Bertugas->value)
                ->update(['status' => StatusArmada::Siaga->value]);
        }

        return $p;
    }

    /**
     * Armada milik bank sampah penjemputan itu dan tidak sedang nonaktif.
     */
    private function armadaSah(Penjemputan $p, int $armadaId): Armada
    {
        $armada = Armada::whereKey($armadaId)->where('bank_sampah_id', $p->bank_sampah_id)->first();

        if (! $armada) {
            throw ValidationException::withMessages(['armada_id' => 'Armada tidak ditemukan di bank sampah ini.']);
        }

        if ($armada->status === StatusArmada::Nonaktif) {
            throw ValidationException::withMessages(['armada_id' => 'Armada sedang nonaktif.']);
        }

        return $armada;
    }

    /**
     * Kunci baris untuk aksi di luar alur maju (jadwal ulang, batal oleh bank, kendala).
     *
     * @param  array<int, StatusPenjemputan>  $boleh
     */
    private function kunciStatus(Penjemputan $penjemputan, array $boleh, string $pesan): Penjemputan
    {
        $p = Penjemputan::whereKey($penjemputan->getKey())->lockForUpdate()->firstOrFail();

        if (! in_array($p->status, $boleh, true)) {
            throw ValidationException::withMessages(['status' => $pesan]);
        }

        return $p;
    }

    /**
     * Ambil ulang baris dengan kunci dan pastikan transisi sah.
     */
    /**
     * Warga menilai penjemputan yang sudah selesai, sekali saja.
     */
    public function nilai(Penjemputan $penjemputan, int $rating, ?string $ulasan): Penjemputan
    {
        return DB::transaction(function () use ($penjemputan, $rating, $ulasan) {
            $p = Penjemputan::whereKey($penjemputan->getKey())->lockForUpdate()->firstOrFail();

            if ($p->status !== StatusPenjemputan::Selesai) {
                throw ValidationException::withMessages(['rating' => 'Penjemputan hanya bisa dinilai setelah selesai.']);
            }
            if ($p->dinilai_at !== null) {
                throw ValidationException::withMessages(['rating' => 'Penjemputan ini sudah kamu nilai.']);
            }

            $p->forceFill(['rating' => $rating, 'ulasan' => $ulasan ?: null, 'dinilai_at' => now()])->save();
            $this->pemberitahuan->jemputDinilai($p);

            return $p;
        });
    }

    private function kunci(Penjemputan $penjemputan, StatusPenjemputan $tujuan): Penjemputan
    {
        $p = Penjemputan::whereKey($penjemputan->getKey())->lockForUpdate()->firstOrFail();

        if (! $p->status->bisaMenjadi($tujuan)) {
            throw ValidationException::withMessages([
                'status' => "Penjemputan berstatus {$p->status->value} tidak bisa diubah menjadi {$tujuan->value}.",
            ]);
        }

        return $p;
    }
}
