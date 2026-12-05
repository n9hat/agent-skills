// Breaks the TypeScript preset on purpose: name, parameter count, console, no TSDoc on an export.
export function Make_Order(a: number, b: number, c: number, d: number, e: number, f: number): number {
  console.log(a);
  return a + b + c + d + e + f;
}
