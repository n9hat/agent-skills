// code-quality standards 1.0.0 · example
/**
 * Orders HTTP API: maps HTTP to OrdersService; holds no business rules.
 */
import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  ParseIntPipe,
  Post,
} from "@nestjs/common";
import {
  ApiBadRequestResponse,
  ApiCreatedResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
} from "@nestjs/swagger";

import { CreateOrderDto, OrderDto } from "./create-order.dto";
import { OrdersService } from "./orders.service";

/** Routes under /v1/orders. */
@ApiTags("orders")
@Controller("v1/orders")
export class OrdersController {
  constructor(private readonly orders: OrdersService) {}

  /** Creates an order for a customer. */
  @Post()
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({ summary: "Create an order" })
  @ApiCreatedResponse({ type: OrderDto })
  @ApiBadRequestResponse({ description: "The body breaks a validation rule" })
  create(@Body() body: CreateOrderDto): Promise<OrderDto> {
    return this.orders.create(body);
  }

  /** Returns one order by its id. */
  @Get(":id")
  @ApiOperation({ summary: "Get an order" })
  @ApiOkResponse({ type: OrderDto })
  @ApiNotFoundResponse({ description: "No order has this id" })
  get(@Param("id", ParseIntPipe) id: number): Promise<OrderDto> {
    return this.orders.get(id);
  }
}
