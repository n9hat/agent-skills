// code-quality standards 1.0.0 · example
/**
 * Customers and orders: plural tables, singular classes; names come from SnakeNamingStrategy.
 * Column types are Postgres; on MySQL use "datetime" with precision 6 (UTC) for timestamps,
 * and add check constraints in a migration (MySQL 8.0.16+): TypeORM skips `@Check` on MySQL.
 */
import {
  Check,
  Column,
  CreateDateColumn,
  Entity,
  Index,
  JoinColumn,
  ManyToOne,
  PrimaryGeneratedColumn,
  UpdateDateColumn,
} from "typeorm";

/** A customer who places orders. */
@Entity({ name: "customers" })
export class Customer {
  @PrimaryGeneratedColumn({ type: "bigint" })
  id!: string; // bigint: TypeORM returns it as a string to keep every digit

  @Column({ type: "varchar", length: 320, unique: true })
  email!: string;

  @Column({ type: "boolean", default: true })
  isActive!: boolean;
}

/** An order; its check constraint name is generated from the expression. */
@Entity({ name: "orders" })
@Check(`total >= 0`)
export class Order {
  @PrimaryGeneratedColumn({ type: "bigint" })
  id!: string;

  @Index()
  @Column({ type: "bigint" })
  customerId!: string;

  @ManyToOne(() => Customer, { onDelete: "RESTRICT" })
  @JoinColumn({ name: "customer_id" })
  customer?: Customer; // not eager: load it in the query that needs it

  @Column({ type: "numeric", precision: 19, scale: 4 })
  total!: string; // numeric: kept as a string; convert with a decimal library

  @Index()
  @Column({ type: "timestamptz", nullable: true })
  paidAt?: Date | null;

  @CreateDateColumn({ type: "timestamptz" })
  createdAt!: Date;

  @UpdateDateColumn({ type: "timestamptz" })
  updatedAt!: Date;
}
