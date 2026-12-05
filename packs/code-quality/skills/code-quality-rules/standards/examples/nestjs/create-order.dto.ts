// code-quality standards 1.0.0 · example
/**
 * HTTP shapes for orders: class-validator checks them, the Swagger decorators document them.
 */
import { ApiProperty } from "@nestjs/swagger";
import { Type } from "class-transformer";
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsInt,
  IsString,
  Length,
  Min,
  ValidateNested,
} from "class-validator";

/** One line of a new order. */
export class OrderLineDto {
  @ApiProperty({ example: "A-1" })
  @IsString()
  @Length(1, 40)
  sku!: string;

  @ApiProperty({ minimum: 1, example: 2 })
  @IsInt()
  @Min(1)
  quantity!: number;

  @ApiProperty({ minimum: 1, description: "Unit price in cents" })
  @IsInt()
  @Min(1)
  unitPriceCents!: number;
}

/** Request body for creating an order. */
export class CreateOrderDto {
  @ApiProperty({ minimum: 1 })
  @IsInt()
  @Min(1)
  customerId!: number;

  @ApiProperty({ type: [OrderLineDto] })
  @ValidateNested({ each: true })
  @Type(() => OrderLineDto)
  @ArrayMinSize(1)
  @ArrayMaxSize(100)
  lines!: OrderLineDto[];
}

/** An order as the API returns it. */
export class OrderDto {
  @ApiProperty()
  id!: number;

  @ApiProperty()
  customerId!: number;

  @ApiProperty({ description: "Total in cents" })
  totalCents!: number;
}
