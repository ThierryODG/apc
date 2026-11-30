<?php

namespace App\Http\Requests\Secretary;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreInquiryRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'customer_id' => ['required', 'exists:customers,id'],
            'product_id' => ['nullable', Rule::exists('products', 'id')->where('is_active', true)],
            'title' => ['required_without:product_id', 'string', 'max:150'],
            'description' => ['nullable', 'string'],
            'estimated_amount' => ['required_without:product_id', 'numeric', 'min:0'],
            'valid_until' => ['nullable', 'date', 'after_or_equal:today'],
        ];
    }
}
