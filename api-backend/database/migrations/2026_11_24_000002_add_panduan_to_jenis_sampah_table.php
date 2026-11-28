<?php

use Database\Seeders\JenisSampahSeeder;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Panduan pilah per jenis sampah untuk warga (apa yang diterima dan cara
     * menyiapkannya). Jenis bawaan diberi teks awal bila masih kosong; DLH
     * bisa mengubahnya kapan saja.
     */
    public function up(): void
    {
        Schema::table('jenis_sampah', function (Blueprint $table) {
            $table->string('panduan', 500)->nullable()->after('satuan');
        });

        foreach (JenisSampahSeeder::PANDUAN as $nama => $panduan) {
            DB::table('jenis_sampah')->where('nama', $nama)->whereNull('panduan')->update(['panduan' => $panduan]);
        }
    }

    public function down(): void
    {
        Schema::table('jenis_sampah', function (Blueprint $table) {
            $table->dropColumn('panduan');
        });
    }
};
