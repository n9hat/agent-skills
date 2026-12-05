<!-- code-quality standards 1.0.0 · managed by /code-quality-rules: do not edit here; put team additions in team.md -->
# NestJS

Standard: [NestJS documentation](https://docs.nestjs.com/) · [OpenAPI with @nestjs/swagger](https://docs.nestjs.com/openapi/introduction) · [class-validator](https://github.com/typestack/class-validator). Read with `typescript.md`.

## Layout

- One module per feature: `src/orders/{orders.module,orders.controller,orders.service,orders.repository}.ts`, `dto/`, `entities/`, and `*.spec.ts` next to each file.
- `AppModule` imports feature modules and global configuration; nothing else.
- Files are `kebab-case` with the Nest role as a suffix: `orders.controller.ts`, `create-order.dto.ts`, `order.entity.ts`.

## Controllers

- A controller maps HTTP to a service call and back: no business rules, no repository access, no `try/catch` for flow.
- Version in the path: `@Controller("v1/orders")`. One `@ApiTags` per controller.
- Every handler has `@ApiOperation({ summary })`, a success decorator with its type (`@ApiOkResponse({ type: OrderDto })`, `@ApiCreatedResponse`) and one decorator per error it can return (`@ApiNotFoundResponse`, `@ApiBadRequestResponse`).
- Status codes are explicit when not 200: `@HttpCode(HttpStatus.CREATED)`, `204` for deletes.
- Parse path and query values with pipes: `@Param("id", ParseIntPipe) id: number`.
- Lists are paginated with bounded `limit`; never return an unbounded list.

## DTOs and validation

- Names say the direction: `CreateOrderDto`, `UpdateOrderDto` (often `PartialType(CreateOrderDto)`), `OrderDto` for output.
- Every field has class-validator decorators and an `@ApiProperty` (with `minimum`, `example` or `description` where it helps).
- Nested objects: `@ValidateNested({ each: true })` with `@Type(() => LineDto)`.
- A global `ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true })` in `main.ts`, so unknown fields are refused.
- Never return an entity directly; map it to an output DTO.

## Services and providers

- Business rules live in services. Inject dependencies through the constructor; depend on an interface with an injection token for anything with I/O (`@Inject(ORDER_REPOSITORY)`), so tests can pass a fake.
- Services throw domain errors (`OrderNotFoundError`), not `HttpException`.
- Use `Logger` with the class name: `private readonly logger = new Logger(OrdersService.name)`; log objects with fields.

## Errors

- One exception filter per error family (`@Catch(OrderNotFoundError)`) maps domain errors to a status and an `{ code, message }` body; registered globally.
- A catch-all filter logs unexpected errors with the request id and returns `500` with a generic body; no stack trace reaches the client.

## Configuration

- `@nestjs/config` with a validation schema; read settings through an injected config service, never `process.env` in feature code.

## OpenAPI file

- Build the document with `SwaggerModule.createDocument(app, config)`, setting a description, contact, servers and tags in the `DocumentBuilder`.
- A script writes it to the committed `openapi.json`; CI regenerates it and fails when it differs. `spectral lint openapi.json` checks it.

## Tests (Jest)

- Unit: `Test.createTestingModule` with the service under test and fakes for its tokens.
- End to end: the app with the database faked or in a container; each route gets one success test and one test per documented error.

## Database

- TypeORM entities and migrations follow `database.md`; set `SnakeNamingStrategy` and `synchronize: false` in the TypeORM module options.

Examples: `examples/nestjs/create-order.dto.ts`, `examples/nestjs/orders.service.ts`, `examples/nestjs/orders.controller.ts`.
