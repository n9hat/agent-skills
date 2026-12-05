// server.ts: HTTP entry point for the inventory API.
import Fastify from 'fastify';

const app = Fastify();
app.get('/health', async () => ({ ok: true }));
await app.listen({ port: 3000 });
