<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Foto profil pengguna (warga, pengelola, bentor) dan foto bank sampah,
     * seperti foto driver dan toko di aplikasi layanan. Berkas disimpan di disk
     * upload; kolom hanya menyimpan path relatifnya.
     */
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->string('foto_path')->nullable()->after('alamat');
        });
        Schema::table('bank_sampah', function (Blueprint $table) {
            $table->string('foto_path')->nullable()->after('alamat');
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn('foto_path');
        });
        Schema::table('bank_sampah', function (Blueprint $table) {
            $table->dropColumn('foto_path');
        });
    }
};
