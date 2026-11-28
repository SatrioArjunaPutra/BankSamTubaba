<?php

namespace App\Http\Requests\Bs;

use App\Enums\TipeSetoran;
use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

/**
 * Saringan riwayat setoran pengelola. Tanggal dibaca sebagai tanggal WIB.
 */
class DaftarSetoranRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /**
     * @return array<string, ValidationRule|array<mixed>|string>
     */
    public function rules(): array
    {
        return [
            'warga_id' => ['nullable', 'integer'],
            'tipe' => ['nullable', Rule::enum(TipeSetoran::class)],
            'dari' => ['nullable', 'date_format:Y-m-d'],
            'sampai' => ['nullable', 'date_format:Y-m-d', 'after_or_equal:dari'],
            'page' => ['nullable', 'integer', 'min:1'],
        ];
    }

    /**
     * @return array<string, string>
     */
    public function attributes(): array
    {
        return ['dari' => 'tanggal awal', 'sampai' => 'tanggal akhir'];
    }
}
