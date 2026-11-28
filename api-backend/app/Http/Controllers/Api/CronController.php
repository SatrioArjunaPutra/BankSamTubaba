<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Pemberitahuan;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Artisan;

/**
 * Pengganti scheduler untuk hosting tanpa proses latar (Vercel Cron).
 * Menjalankan tugas harian yang sama dengan routes/console.php.
 */
class CronController extends Controller
{
    public function pangkas(Request $request): JsonResponse
    {
        $rahasia = (string) config('banksampah.cron_secret');
        abort_if($rahasia === '', 404);
        abort_unless(hash_equals('Bearer '.$rahasia, (string) $request->header('Authorization')), 401, 'Tidak diizinkan.');

        Artisan::call('sanctum:prune-expired', ['--hours' => 24]);
        Artisan::call('model:prune', ['--model' => [Pemberitahuan::class]]);

        return $this->sukses('Pembersihan terjadwal selesai.', null);
    }
}
