<?php

namespace App\Http\Controllers\Api\Bs;

use App\Http\Controllers\Controller;
use App\Http\Requests\Bs\CatatPenjualanPengepulRequest;
use App\Http\Resources\PenjualanPengepulResource;
use App\Models\BankSampah;
use App\Models\PenjualanPengepul;
use App\Services\GudangService;
use App\Support\Uang;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class PenjualanPengepulController extends Controller
{
    public function index(Request $request)
    {
        $penjualan = PenjualanPengepul::milik($request->user())
            ->with('jenisSampah')
            ->when($request->filled('dari'), fn ($q) => $q->whereDate('tanggal', '>=', $request->date('dari')))
            ->when($request->filled('sampai'), fn ($q) => $q->whereDate('tanggal', '<=', $request->date('sampai')))
            ->orderByDesc('tanggal')
            ->latest('id')
            ->paginate(20)
            ->withQueryString();

        return $this->daftar(PenjualanPengepulResource::collection($penjualan), 'Riwayat penjualan ke pengepul berhasil dimuat.');
    }

    /**
     * Berat yang dijual tidak boleh melebihi stok gudang jenis itu. Baris bank
     * sampah dikunci agar dua penjualan bersamaan tidak sama-sama lolos.
     */
    public function store(CatatPenjualanPengepulRequest $request, GudangService $gudang)
    {
        $data = $request->validated();
        $bankId = $request->user()->bank_sampah_id;

        $penjualan = DB::transaction(function () use ($data, $bankId, $request, $gudang) {
            BankSampah::whereKey($bankId)->lockForUpdate()->first();
            $stokSen = $gudang->stokSen($bankId, (int) $data['jenis_sampah_id']);

            if (Uang::keSen($data['berat_kg']) > $stokSen) {
                throw ValidationException::withMessages([
                    'berat_kg' => 'Stok gudang jenis ini tinggal '.rtrim(rtrim(number_format(max($stokSen, 0) / 100, 2, ',', '.'), '0'), ',').' kg.',
                ]);
            }

            return PenjualanPengepul::create([
                'bank_sampah_id' => $request->user()->bank_sampah_id,
                'nama_pengepul' => $data['nama_pengepul'],
                'jenis_sampah_id' => $data['jenis_sampah_id'],
                'berat_kg' => $data['berat_kg'],
                'harga_per_kg' => $data['harga_per_kg'],
                'total' => Uang::dariSen(Uang::kali($data['berat_kg'], $data['harga_per_kg'])),
                'tanggal' => $data['tanggal'] ?? now()->toDateString(),
                'dicatat_oleh' => $request->user()->id,
            ]);
        });

        return $this->sukses('Penjualan ke pengepul berhasil dicatat.', new PenjualanPengepulResource($penjualan->load('jenisSampah')), 201);
    }
}
