// code-quality standards 1.0.0 · example
/**
 * Order form: collects one line and hands it to the caller; no API calls or business rules here.
 */
import { useId, useState, type SubmitEvent } from "react";

/** What the form submits. */
export interface OrderLineInput {
  sku: string;
  quantity: number;
}

/** Props for {@link OrderForm}. */
export interface OrderFormProps {
  onSubmit: (line: OrderLineInput) => void;
  isSaving?: boolean;
}

/** A labelled, keyboard-usable form for one order line. */
export function OrderForm({ onSubmit, isSaving = false }: OrderFormProps) {
  const id = useId();
  const [sku, setSku] = useState("");
  const [quantity, setQuantity] = useState(1);
  const hasSku = sku.trim().length > 0;

  function handleSubmit(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    onSubmit({ sku: sku.trim(), quantity });
  }

  return (
    <form onSubmit={handleSubmit} aria-label="New order line">
      <label htmlFor={`${id}-sku`}>SKU</label>
      <input
        id={`${id}-sku`}
        value={sku}
        onChange={(e) => {
          setSku(e.target.value);
        }}
        required
      />
      <label htmlFor={`${id}-quantity`}>Quantity</label>
      <input
        id={`${id}-quantity`}
        type="number"
        min={1}
        value={quantity}
        onChange={(e) => {
          setQuantity(Number(e.target.value));
        }}
      />
      <button type="submit" disabled={!hasSku || isSaving}>
        {isSaving ? "Saving…" : "Add line"}
      </button>
    </form>
  );
}
