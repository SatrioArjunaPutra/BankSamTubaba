<?php

namespace App\Http\Requests\Bs;

use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Foundation\Http\FormRequest;

/**
 * Bulan kinerja bentor (format 2026-11, WIB); kosong berarti bulan ini.
 */
class KinerjaBentorRequest extends FormRequest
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
            'bulan' => ['nullable', 'date_format:Y-m', 'before_or_equal:'.now('Asia/Jakarta')->format('Y-m')],
        ];
    }

    /**
     * @return array<string, string>
     */
    public function attributes(): array
    {
        return ['bulan' => 'bulan'];
    }
}
