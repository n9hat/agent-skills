// code-quality standards 1.0.0 · example
/**
 * Order service: business rules; storage is injected through the ORDER_REPOSITORY token.
 */
import { Inject, Injectable, Logger } from "@nestjs/common";

import type { CreateOrderDto, OrderDto } from "./create-order.dto";

/** No order has the requested id; an exception filter maps it to 404. */
export class OrderNotFoundError extends Error {
  override readonly name = "OrderNotFoundError";
}

/** Where orders are stored. */
export interface OrderRepository {
  add(customerId: number, totalCents: number): Promise<OrderDto>;
  findById(id: number): Promise<OrderDto | undefined>;
}

/** Injection token for the order repository. */
export const ORDER_REPOSITORY = Symbol("ORDER_REPOSITORY");

/** Places and reads orders. */
@Injectable()
export class OrdersService {
  private readonly logger = new Logger(OrdersService.name);

  constructor(
    @Inject(ORDER_REPOSITORY) private readonly orders: OrderRepository,
  ) {}

  /** Creates an order and returns it with its id. */
  async create(body: CreateOrderDto): Promise<OrderDto> {
    const totalCents = body.lines.reduce(
      (sum, l) => sum + l.quantity * l.unitPriceCents,
      0,
    );
    const order = await this.orders.add(body.customerId, totalCents);
    this.logger.log({ msg: "order placed", orderId: order.id });
    return order;
  }

  /**
   * Returns one order.
   *
   * @throws {@link OrderNotFoundError} When no order has this id.
   */
  async get(id: number): Promise<OrderDto> {
    const order = await this.orders.findById(id);
    if (!order) throw new OrderNotFoundError(`no order ${String(id)}`);
    return order;
  }
}
