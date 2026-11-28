<?php

namespace App\Http\Controllers\Api\Bs;

use App\Http\Controllers\Controller;
use App\Http\Requests\Bs\BatalkanSetoranRequest;
use App\Http\Requests\Bs\CatatSetoranRequest;
use App\Http\Requests\Bs\DaftarSetoranRequest;
use App\Http\Resources\SetoranResource;
use App\Models\Setoran;
use App\Services\SetoranService;
use Carbon\CarbonImmutable;
use Illuminate\Database\Eloquent\Builder;

class SetoranController extends Controller
{
    /**
     * Tanggal saringan dibaca sebagai WIB, sedangkan created_at disimpan dalam UTC.
     * Daftar memuat setoran batal; ringkasan hanya menghitung setoran yang berlaku.
     */
    public function index(DaftarSetoranRequest $request)
    {
        $wib = fn (string $tanggal) => CarbonImmutable::createFromFormat('Y-m-d', $tanggal, 'Asia/Jakarta');
        $saring = fn (Builder $q) => $q->milik($request->user())
            ->when($request->filled('warga_id'), fn ($q) => $q->where('warga_id', $request->integer('warga_id')))
            ->when($request->filled('tipe'), fn ($q) => $q->where('tipe', $request->string('tipe')))
            ->when($request->filled('dari'), fn ($q) => $q->where('created_at', '>=', $wib($request->validated('dari'))->startOfDay()->utc()))
            ->when($request->filled('sampai'), fn ($q) => $q->where('created_at', '<=', $wib($request->validated('sampai'))->endOfDay()->utc()));

        $setoran = $saring(Setoran::denganBatal())
            ->with(['warga:id,name,foto_path', 'items.jenisSampah'])
            ->latest()
            ->latest('id')
            ->paginate(20)
            ->withQueryString();

        $angka = $saring(Setoran::query())
            ->selectRaw('count(*) as jumlah, coalesce(sum(total_kg), 0) as total_kg, coalesce(sum(total_nilai), 0) as total_nilai')
            ->selectRaw("coalesce(sum(case when tipe = 'donasi' then total_kg else 0 end), 0) as kg_donasi")
            ->toBase()
            ->first();

        return $this->daftar(SetoranResource::collection($setoran), 'Riwayat setoran berhasil dimuat.', [
            'ringkasan' => [
                'jumlah' => (int) $angka->jumlah,
                'total_kg' => round((float) $angka->total_kg, 2),
                'kg_donasi' => round((float) $angka->kg_donasi, 2),
                'total_nilai' => round((float) $angka->total_nilai, 2),
            ],
        ]);
    }

    public function store(CatatSetoranRequest $request, SetoranService $service)
    {
        $setoran = $service->catat($request->user(), $request->validated());

        return $this->sukses(
            $setoran->tipe->value === 'donasi' ? 'Donasi sampah berhasil dicatat.' : 'Setoran berhasil dicatat.',
            [
                'setoran' => new SetoranResource($setoran->load(['warga:id,name,foto_path', 'items.jenisSampah'])),
                'saldo_sekarang' => (float) ($setoran->saldo_setelah ?? $setoran->nasabah->saldo),
            ],
            201,
        );
    }

    /** Bank sampah lain mendapat 404, seperti data yang memang tidak ada. */
    public function batal(BatalkanSetoranRequest $request, SetoranService $service, int $setoran)
    {
        $data = Setoran::denganBatal()->milik($request->user())->findOrFail($setoran);
        $hasil = $service->batalkan($data, $request->user(), $request->validated('alasan'));

        return $this->sukses('Setoran berhasil dibatalkan.', new SetoranResource($hasil->load(['warga:id,name,foto_path', 'items.jenisSampah'])));
    }
}
