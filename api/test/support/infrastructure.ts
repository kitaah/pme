import { NatsContainer } from '@testcontainers/nats';
import { PostgreSqlContainer } from '@testcontainers/postgresql';
import { GenericContainer, Wait } from 'testcontainers';

export interface PostgresInfo {
  host: string;
  port: number;
  user: string;
  password: string;
  database: string;
  stop: () => Promise<void>;
}

export interface NatsInfo {
  host: string;
  port: number;
  user: string;
  password: string;
  stop: () => Promise<void>;
}

/**
 * PostgreSQL de test : un conteneur jetable (Testcontainers, comme dans le projet Spring).
 * Si TEST_DB_HOST est defini, on utilise a la place un PostgreSQL deja lance (utile sans Docker).
 */
export async function startPostgres(database: string): Promise<PostgresInfo> {
  if (process.env.TEST_DB_HOST) {
    return {
      host: process.env.TEST_DB_HOST,
      port: Number(process.env.TEST_DB_PORT ?? 5432),
      user: process.env.TEST_DB_USER ?? 'postgres',
      password: process.env.TEST_DB_PASSWORD ?? 'postgres',
      database: process.env.TEST_DB_NAME ?? database,
      stop: async () => undefined,
    };
  }
  const container = await new PostgreSqlContainer('postgres:18-alpine').withDatabase(database).start();
  return {
    host: container.getHost(),
    port: container.getPort(),
    user: container.getUsername(),
    password: container.getPassword(),
    database,
    stop: async () => {
      await container.stop();
    },
  };
}

/**
 * NATS reel (meme version que le cluster), avec JetStream active : sans `withJetStream()`, le
 * serveur ne garde aucun message et les flux ne peuvent pas etre declares.
 */
export async function startNats(): Promise<NatsInfo> {
  const container = await new NatsContainer('nats:2.14-alpine')
    .withJetStream()
    .withUsername('test')
    .withPass('test')
    .start();
  let stopped = false;
  return {
    host: container.getHost(),
    port: container.getMappedPort(4222),
    user: 'test',
    password: 'test',
    // idempotent : un test peut arreter le broker pour simuler une panne, le nettoyage final le rappelle
    stop: async () => {
      if (!stopped) {
        stopped = true;
        await container.stop();
      }
    },
  };
}

/** Attend qu'une condition devienne vraie (sondage toutes les 200 ms). */
export async function waitFor<T>(
  probe: () => Promise<T | undefined | false>,
  timeoutMs = 20_000,
  label = 'condition',
): Promise<T> {
  const deadline = Date.now() + timeoutMs;
  for (;;) {
    const value = await probe();
    if (value) {
      return value;
    }
    if (Date.now() > deadline) {
      throw new Error(`Delai depasse en attendant : ${label}`);
    }
    await new Promise((resolve) => setTimeout(resolve, 200));
  }
}

export interface GarageInfo {
  endpoint: string;
  region: string;
  bucket: string;
  accessKey: string;
  secretKey: string;
  stop: () => Promise<void>;
}

/** Meme image que le cluster (k8s/05-garage.yaml) : le test porte sur le stockage reellement deploye. */
const GARAGE_IMAGE = 'dxflrs/garage:v1.1.0@sha256:fdb8272fcbe643eef830ee17874d5d4ed623a86501f1acbac8012583113b1c26';

/** Meme configuration qu'en deploiement (k8s/config/garage.toml), un seul noeud, secrets de test. */
const GARAGE_CONFIG = `
metadata_dir = "/var/lib/garage/meta"
data_dir = "/var/lib/garage/data"
db_engine = "sqlite"
replication_factor = 1
rpc_bind_addr = "[::]:3901"
rpc_public_addr = "127.0.0.1:3901"

[s3_api]
s3_region = "garage"
api_bind_addr = "[::]:3900"
root_domain = ".s3.garage.localhost"

[admin]
api_bind_addr = "[::]:3903"
`;

/**
 * Garage reel (stockage objet compatible S3) dans un conteneur jetable. Apres le demarrage, la meme
 * mise en service que `make garage-init` : disposition des donnees, depot (bucket) et cle d'acces.
 * Le test ecrit donc dans le stockage utilise par le POC, pas dans un double compatible S3.
 */
export async function startGarage(): Promise<GarageInfo> {
  const bucket = 'pme-photos';
  const accessKey = 'GK' + 'a1b2c3d4e5f6a7b8c9d0e1f2';
  const secretKey = 'f'.repeat(32) + '0'.repeat(32);
  const container = await new GenericContainer(GARAGE_IMAGE)
    .withEnvironment({
      GARAGE_RPC_SECRET: '1'.repeat(64),
      GARAGE_ADMIN_TOKEN: 'test-admin-token',
    })
    .withCopyContentToContainer([{ content: GARAGE_CONFIG, target: '/etc/garage.toml' }])
    .withExposedPorts(3900, 3903)
    // L'image de Garage n'a pas de shell : l'attente par ports ouverts (qui l'utilise) ne peut pas marcher.
    // On sonde donc l'API d'administration depuis l'hote : 503 tant que la disposition n'est pas
    // appliquee, mais le serveur repond, ce qui suffit pour lancer la mise en service.
    .withWaitStrategy(Wait.forHttp('/health', 3903).forStatusCodeMatching((status) => status === 200 || status === 503))
    .start();

  // La ligne de commande `garage` repond quelques instants apres l'ouverture des ports : on reessaie.
  const garage = async (...args: string[]): Promise<string> => {
    const { exitCode, output } = await container.exec(['/garage', ...args]);
    if (exitCode !== 0) {
      throw new Error(`garage ${args.join(' ')} : code ${exitCode} : ${output}`);
    }
    return output.trim();
  };
  try {
    const nodeId = await waitFor(
      async () => (await garage('node', 'id', '-q').catch(() => '')).split('@')[0] || false,
      30_000,
      'la ligne de commande de Garage',
    );
    await garage('layout', 'assign', '-z', 'dc1', '-c', '1G', nodeId);
    await garage('layout', 'apply', '--version', '1');
    await garage('bucket', 'create', bucket);
    await garage('key', 'import', '--yes', '-n', 'test', accessKey, secretKey);
    await garage('bucket', 'allow', '--read', '--write', bucket, '--key', 'test');
  } catch (error) {
    await container.stop();
    throw error;
  }

  return {
    endpoint: `http://${container.getHost()}:${container.getMappedPort(3900)}`,
    region: 'garage',
    bucket,
    accessKey,
    secretKey,
    stop: async () => {
      await container.stop();
    },
  };
}
