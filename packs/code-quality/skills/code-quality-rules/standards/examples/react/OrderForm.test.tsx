// code-quality standards 1.0.0 · example
// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

import { OrderForm } from "./OrderForm";

afterEach(cleanup);

describe("OrderForm", () => {
  it("submits the trimmed SKU and the quantity", () => {
    const onSubmit = vi.fn();
    render(<OrderForm onSubmit={onSubmit} />);

    fireEvent.change(screen.getByLabelText("SKU"), {
      target: { value: " A-1 " },
    });
    fireEvent.change(screen.getByLabelText("Quantity"), {
      target: { value: "3" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Add line" }));

    expect(onSubmit).toHaveBeenCalledWith({ sku: "A-1", quantity: 3 });
  });

  it("keeps the button disabled until a SKU is entered", () => {
    render(<OrderForm onSubmit={vi.fn()} />);

    expect(screen.getByRole("button", { name: "Add line" })).toHaveProperty(
      "disabled",
      true,
    );
  });
});
