// code-quality standards 1.0.0 · TypeScript and JavaScript preset (ESLint 9 flat config).
// ESLint stays on 9: eslint-plugin-react and eslint-plugin-jsx-a11y do not support 10 yet.
// /code-quality-rules copies this file, keeps the blocks for the frameworks the repository uses
// and sets NODE_FILES and REACT_FILES to its folders. LIMITS come from code-quality-rules.md.
import js from "@eslint/js";
import { defineConfig } from "eslint/config";
import jsdoc from "eslint-plugin-jsdoc";
import jsxA11y from "eslint-plugin-jsx-a11y";
import n from "eslint-plugin-n";
import react from "eslint-plugin-react";
import reactHooks from "eslint-plugin-react-hooks";
import tsdoc from "eslint-plugin-tsdoc";
import globals from "globals";
import tseslint from "typescript-eslint";

const LIMITS = {
  functionLines: 50,
  params: 5,
  complexity: 15,
  fileLines: 400,
  nesting: 3,
};
const NODE_FILES = ["src/**/*.ts"]; // Node services (Express, NestJS)
const REACT_FILES = ["**/*.{tsx,jsx}"];
const TEST_FILES = ["**/*.{spec,test}.{ts,tsx}"];

const naming = [
  "error",
  { selector: "default", format: ["camelCase"], leadingUnderscore: "allow" },
  { selector: "variable", format: ["camelCase", "UPPER_CASE", "PascalCase"] },
  {
    selector: "variable",
    types: ["boolean"],
    format: ["PascalCase"],
    prefix: ["is", "has", "can", "should", "was"],
  },
  { selector: "function", format: ["camelCase", "PascalCase"] },
  { selector: "typeLike", format: ["PascalCase"] },
  { selector: "enumMember", format: ["PascalCase"] },
  { selector: ["objectLiteralProperty", "import"], format: null },
];

export default defineConfig(
  { ignores: ["dist/", "build/", "coverage/", "**/generated/**"] },
  js.configs.recommended,
  tseslint.configs.strictTypeChecked,
  tseslint.configs.stylisticTypeChecked,
  {
    languageOptions: {
      parserOptions: {
        projectService: true,
        tsconfigRootDir: import.meta.dirname,
      },
    },
    plugins: { jsdoc, tsdoc },
    rules: {
      "max-lines-per-function": [
        "error",
        { max: LIMITS.functionLines, skipBlankLines: true, skipComments: true },
      ],
      "max-params": ["error", LIMITS.params],
      complexity: ["error", LIMITS.complexity],
      "max-lines": [
        "error",
        { max: LIMITS.fileLines, skipBlankLines: true, skipComments: true },
      ],
      "max-depth": ["error", LIMITS.nesting],
      "no-console": "error",
      eqeqeq: "error",
      "@typescript-eslint/naming-convention": naming,
      // An _ prefix marks an argument kept on purpose, e.g. Express's four-argument error handler.
      "@typescript-eslint/no-unused-vars": [
        "error",
        { argsIgnorePattern: "^_", varsIgnorePattern: "^_" },
      ],
      // Docs on exported API; methods only when public and not overriding a documented base method.
      "jsdoc/require-jsdoc": [
        "error",
        {
          publicOnly: true,
          require: {
            FunctionDeclaration: true,
            ClassDeclaration: true,
            ArrowFunctionExpression: true,
          },
          contexts: [
            "TSInterfaceDeclaration",
            "TSTypeAliasDeclaration",
            "MethodDefinition:not([override=true]):not([kind='constructor']):not([accessibility=/private|protected/])",
          ],
        },
      ],
      "tsdoc/syntax": "error",
    },
  },
  {
    files: NODE_FILES,
    ...n.configs["flat/recommended"],
    rules: {
      ...n.configs["flat/recommended"].rules,
      "n/no-missing-import": "off",
    },
  },
  {
    files: REACT_FILES,
    ...react.configs.flat.recommended,
    languageOptions: {
      ...react.configs.flat.recommended.languageOptions,
      globals: globals.browser,
    },
    settings: { react: { version: "detect" } },
  },
  { files: REACT_FILES, ...react.configs.flat["jsx-runtime"] },
  { files: REACT_FILES, ...reactHooks.configs.flat.recommended },
  { files: REACT_FILES, ...jsxA11y.flatConfigs.recommended },
  {
    files: TEST_FILES,
    rules: { "max-lines-per-function": "off", "jsdoc/require-jsdoc": "off" },
  },
  { files: ["**/*.{js,mjs,cjs}"], ...tseslint.configs.disableTypeChecked }, // config files and plain JS
);
