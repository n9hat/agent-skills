<!-- code-quality standards 1.0.0 · managed by /code-quality-rules: do not edit here; put team additions in team.md -->
# React (Vite)

Standard: [Rules of React](https://react.dev/reference/rules) · [Rules of Hooks](https://react.dev/reference/rules/rules-of-hooks) · [WAI-ARIA authoring practices](https://www.w3.org/WAI/ARIA/apg/) · [Testing Library guiding principles](https://testing-library.com/docs/guiding-principles). Read with `typescript.md`.

ESLint (react, react-hooks, jsx-a11y) checks the rules of hooks, keys, missing labels and unsafe patterns. This guide covers what it cannot check.

## Layout

- One folder per feature: `src/features/orders/` with components, hooks, API calls and tests side by side. Shared building blocks in `src/components/`.
- One component per file, named like the file: `OrderForm.tsx` exports `OrderForm`. Hooks are `useX.ts`.
- Components show things and raise events. API calls live in hooks or a data library (`useOrders()`), business rules in plain functions you can test without React.

## Components

- Function components with a named props type: `interface OrderFormProps { onSubmit: (line: OrderLineInput) => void }`.
- Props describe intent: `onSubmit`, `isSaving`, `orders`; event props start with `on`, booleans with `is`/`has`.
- Keep components small; when the JSX needs a comment to explain a section, extract that section into a component.
- Derive values during render instead of copying props into state. No `useEffect` to sync one state from another.
- Lists have stable keys from the data (`order.id`), never the array index for lists that change.

## Hooks and state

- Local state with `useState`; shared or server state with a data library (TanStack Query or similar) or context, not prop chains through many levels.
- `useEffect` only to sync with something outside React (subscriptions, timers, the DOM); every effect cleans up what it starts.
- Custom hooks return named values (`{ orders, isLoading, error }`), not tuples longer than two.

## Accessibility

- Every input has a visible `<label htmlFor>`; buttons are `<button type="...">` with text, not clickable `<div>`s.
- Everything works with the keyboard; focus moves to dialogs and back.
- Images have `alt` text (empty `alt=""` when decorative). Colour is never the only signal.

## Data and errors

- Every request shows loading, error and empty states.
- An error boundary per page shows a fallback and reports the error; forms show field errors next to the field.
- Validate user input with the same zod schema the API uses when you can share it.

## Styling

- One approach per project (CSS modules or one utility framework), no inline style objects except for computed values.

## Tests (Vitest and Testing Library)

- Test what the user sees and does: find elements by role and label (`getByRole("button", { name: "Add line" })`, `getByLabelText("SKU")`), not by class or test id.
- One behaviour per test: rendering with props, a user action and its result, and the error state.
- Fake the network at the boundary (MSW or a fake data hook); never mock the component under test.

Examples: `examples/react/OrderForm.tsx`, `examples/react/OrderForm.test.tsx`.
