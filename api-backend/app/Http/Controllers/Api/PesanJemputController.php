<?php

namespace App\Http\Controllers\Api;

use App\Enums\StatusPenjemputan;
use App\Enums\UserRole;
use App\Http\Controllers\Controller;
use App\Http\Requests\KirimPesanJemputRequest;
use App\Models\Penjemputan;
use App\Models\PesanJemput;
use App\Models\User;
use App\Services\PemberitahuanService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Chat warga dengan bentor yang ditugaskan, per penjemputan. Mobile memanggil
 * GET ?after_id= tiap 3 detik saat layar chat terbuka (polling, bukan WebSocket).
 *
 * - Warga pemilik penjemputan dan bentor pengemudi armadanya: baca & kirim.
 * - Pengelola bank itu: hanya membaca, untuk menengahi bila ada masalah.
 * - Selain itu: 404, seolah penjemputan tidak ada.
 */
class PesanJemputController extends Controller
{
    /** Pesan hanya bisa dikirim selama bentor sudah ditugaskan dan sampah belum selesai ditimbang. */
    private const STATUS_TERBUKA = [StatusPenjemputan::Dijadwalkan, StatusPenjemputan::Menuju, StatusPenjemputan::Diambil];

    public function index(Request $request, Penjemputan $penjemputan): JsonResponse
    {
        $user = $request->user();
        $peran = $this->peran($user, $penjemputan);
        $request->validate(['after_id' => ['nullable', 'integer', 'min:0']]);

        $pesan = PesanJemput::where('penjemputan_id', $penjemputan->id)
            ->when($request->filled('after_id'), fn ($q) => $q->where('id', '>', (int) $request->input('after_id')))
            ->orderBy('id')
            ->limit(200)
            ->get();

        return $this->sukses('Pesan berhasil dimuat.', [
            'pesan' => $pesan->map(fn (PesanJemput $p) => $this->bentuk($p, $user))->values(),
            'bisa_kirim' => $peran !== 'pengelola' && $this->terbuka($penjemputan),
            'lawan' => $this->lawan($user, $penjemputan),
            // Untuk kepala chat: lokasi jemput dan tahapnya, bukan nomor penjemputan
            'penjemputan' => ['alamat' => $penjemputan->alamat, 'status' => $penjemputan->status->value],
        ]);
    }

    public function kirim(KirimPesanJemputRequest $request, Penjemputan $penjemputan, PemberitahuanService $pemberitahuan): JsonResponse
    {
        $user = $request->user();

        if ($this->peran($user, $penjemputan) === 'pengelola') {
            abort(403);
        }

        if (! $this->terbuka($penjemputan)) {
            return response()->json([
                'status' => 'gagal',
                'pesan' => 'Percakapan sudah ditutup karena penjemputan tidak berjalan.',
            ], 422);
        }

        $pesan = DB::transaction(function () use ($request, $user, $penjemputan, $pemberitahuan) {
            $pesan = PesanJemput::create([
                'penjemputan_id' => $penjemputan->id,
                'pengirim_id' => $user->id,
                'isi' => $request->validated('isi'),
            ]);

            $penerimaId = $user->id === (int) $penjemputan->warga_id ? $penjemputan->armada?->driver_id : $penjemputan->warga_id;
            if ($penerimaId) {
                $pemberitahuan->pesanJemput($pesan, $user, (int) $penerimaId);
            }

            return $pesan;
        });

        return $this->sukses('Pesan terkirim.', $this->bentuk($pesan, $user), 201);
    }

    /** Tandai pesan dari lawan bicara sebagai sudah dibaca. */
    public function baca(Request $request, Penjemputan $penjemputan, PemberitahuanService $pemberitahuan): JsonResponse
    {
        $user = $request->user();
        $peran = $this->peran($user, $penjemputan);

        $jumlah = $peran === 'pengelola' ? 0 : PesanJemput::where('penjemputan_id', $penjemputan->id)
            ->where('pengirim_id', '!=', $user->id)
            ->whereNull('dibaca_at')
            ->update(['dibaca_at' => now()]);
        $pemberitahuan->bacaPesanJemput($user->id, $penjemputan->id);

        return $this->sukses('Pesan ditandai dibaca.', ['jumlah' => $jumlah]);
    }

    /**
     * Peran pengguna dalam penjemputan ini; selain peserta dijawab 404.
     */
    private function peran(User $user, Penjemputan $penjemputan): string
    {
        $peran = match (true) {
            $user->hasRole(UserRole::Warga) && (int) $penjemputan->warga_id === $user->id => 'warga',
            $user->hasRole(UserRole::Bentor) && $penjemputan->armada_id !== null
                && (int) $penjemputan->armada?->driver_id === $user->id => 'bentor',
            $user->hasRole(UserRole::BankSampah) && $penjemputan->dimilikiOleh($user) => 'pengelola',
            default => null,
        };

        abort_if($peran === null, 404);

        return $peran;
    }

    private function terbuka(Penjemputan $penjemputan): bool
    {
        return $penjemputan->armada_id !== null && in_array($penjemputan->status, self::STATUS_TERBUKA, true);
    }

    /**
     * @return array{name: string, peran: string, foto_url: string|null}|null
     */
    private function lawan(User $user, Penjemputan $penjemputan): ?array
    {
        if ($user->id === (int) $penjemputan->warga_id) {
            $driver = $penjemputan->armada?->driver;

            return $driver ? ['name' => $driver->name, 'peran' => 'bentor', 'foto_url' => $driver->fotoUrl()] : null;
        }

        return ['name' => $penjemputan->warga?->name ?? 'Warga', 'peran' => 'warga', 'foto_url' => $penjemputan->warga?->fotoUrl()];
    }

    /**
     * @return array<string, mixed>
     */
    private function bentuk(PesanJemput $pesan, User $user): array
    {
        return [
            'id' => $pesan->id,
            'isi' => $pesan->isi,
            'pengirim_id' => $pesan->pengirim_id,
            'milik_saya' => (int) $pesan->pengirim_id === $user->id,
            'dibaca' => $pesan->dibaca_at !== null,
            'created_at' => $pesan->created_at?->toIso8601String(),
        ];
    }
}
