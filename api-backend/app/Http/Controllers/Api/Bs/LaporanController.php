<?php

namespace App\Http\Controllers\Api\Bs;

use App\Enums\UserRole;
use App\Http\Controllers\Controller;
use App\Models\BankSampah;
use App\Models\User;
use App\Services\LaporanBulananService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\URL;

/**
 * Laporan bulanan pengelola. Unduhan memakai tautan bertanda tangan yang
 * berlaku singkat, karena browser yang membuka berkas tidak membawa token.
 */
class LaporanController extends Controller
{
    private const BERLAKU_MENIT = 10;

    public function show(Request $request, LaporanBulananService $laporan): JsonResponse
    {
        $bulan = $this->bulan($request);
        $user = $request->user();
        $bank = BankSampah::findOrFail($user->bank_sampah_id);

        // Relatif agar tanda tangan tetap sah di balik proxy HTTPS hosting
        $tautan = URL::temporarySignedRoute(
            'bs.laporan.unduh',
            now()->addMinutes(self::BERLAKU_MENIT),
            ['bank' => $bank->id, 'bulan' => $bulan, 'oleh' => $user->id],
            absolute: false,
        );

        return $this->sukses('Laporan bulanan berhasil dimuat.', [
            ...$laporan->isi($bank, $bulan),
            'tautan_unduh' => $tautan,
            'tautan_berlaku_menit' => self::BERLAKU_MENIT,
        ]);
    }

    public function unduh(Request $request, LaporanBulananService $laporan): Response
    {
        $bulan = $this->bulan($request);
        $bank = BankSampah::findOrFail($request->integer('bank'));

        // Tautan tidak berlaku lagi bila pembuatnya dinonaktifkan atau pindah bank
        $oleh = User::find($request->integer('oleh'));
        abort_unless(
            $oleh && $oleh->is_aktif && $oleh->hasRole(UserRole::BankSampah) && (int) $oleh->bank_sampah_id === $bank->id,
            403,
            'Tautan laporan tidak berlaku.',
        );

        return response($laporan->csv($laporan->isi($bank, $bulan)), 200, [
            'Content-Type' => 'text/csv; charset=UTF-8',
            'Content-Disposition' => "attachment; filename=\"laporan-{$bank->kode}-{$bulan}.csv\"",
            'Cache-Control' => 'no-store',
        ]);
    }

    private function bulan(Request $request): string
    {
        $request->validate(
            ['bulan' => ['nullable', 'date_format:Y-m', 'before_or_equal:'.now('Asia/Jakarta')->format('Y-m')]],
            [],
            ['bulan' => 'bulan'],
        );

        return $request->input('bulan') ?? now('Asia/Jakarta')->format('Y-m');
    }
}
