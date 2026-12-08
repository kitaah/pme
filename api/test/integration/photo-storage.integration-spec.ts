import { GetObjectCommand, ListObjectsV2Command, S3Client } from '@aws-sdk/client-s3';
import { UnsupportedMediaTypeException } from '@nestjs/common';
import sharp from 'sharp';
import { PhotoStorageService } from '../../src/storage/photo-storage.service';
import { GarageInfo, startGarage, waitFor } from '../support/infrastructure';

/**
 * Stockage des photos face a un VRAI Garage (conteneur jetable, meme image que le cluster) : ce que
 * les tests unitaires, qui simulent le client S3, ne peuvent pas prouver. On verifie que l'objet
 * existe vraiment dans le depot, qu'il est relu identique, que l'URL signee fonctionne et que la
 * suppression est effective. Necessite Docker. Lancer avec `npm run test:integration`.
 */
describe('Stockage des photos avec Garage (integration)', () => {
  let garage: GarageInfo;
  let reader: S3Client;
  let service: PhotoStorageService;

  const png = (width: number, height: number) =>
    sharp({ create: { width, height, channels: 3, background: '#c9303f' } })
      .png()
      .toBuffer();

  const readObject = async (key: string): Promise<{ body: Buffer; contentType?: string }> => {
    const res = await reader.send(new GetObjectCommand({ Bucket: garage.bucket, Key: key }));
    return { body: Buffer.from(await res.Body!.transformToByteArray()), contentType: res.ContentType };
  };
  const countObjects = async (): Promise<number> =>
    (await reader.send(new ListObjectsV2Command({ Bucket: garage.bucket }))).KeyCount ?? 0;

  beforeAll(async () => {
    garage = await startGarage();
    reader = new S3Client({
      region: garage.region,
      endpoint: garage.endpoint,
      forcePathStyle: true,
      credentials: { accessKeyId: garage.accessKey, secretAccessKey: garage.secretKey },
    });
    service = new PhotoStorageService({
      endpoint: garage.endpoint,
      publicEndpoint: garage.endpoint,
      region: garage.region,
      bucket: garage.bucket,
      accessKey: garage.accessKey,
      secretKey: garage.secretKey,
      urlTtlSeconds: 300,
    });
    // La disposition des donnees prend effet apres quelques instants : on attend que le depot reponde.
    await waitFor(
      () =>
        countObjects().then(
          () => true,
          () => false,
        ),
      30_000,
      'le depot Garage',
    );
  });

  afterAll(async () => {
    reader?.destroy();
    await garage?.stop();
  });

  it('enregistre la photo dans le depot sous pending/, en WebP, et la reduit a 1600 px', async () => {
    const stored = await service.store(await png(4000, 3000));

    expect(stored.mime).toBe('image/webp');
    expect(stored.key).toMatch(/^pending\/[0-9a-f-]{36}\.webp$/);
    const { body, contentType } = await readObject(stored.key);
    expect(contentType).toBe('image/webp');
    const meta = await sharp(body).metadata();
    expect(meta.format).toBe('webp');
    expect(meta.width).toBe(1600);
    expect(meta.height).toBe(1200);
  });

  it('donne une URL signee qui permet de relire la photo, identique a celle enregistree', async () => {
    const stored = await service.store(await png(40, 20));

    const url = await service.signedUrl(stored.key);

    expect(url).toContain(stored.key);
    const res = await fetch(url!);
    expect(res.status).toBe(200);
    expect(Buffer.from(await res.arrayBuffer()).equals((await readObject(stored.key)).body)).toBe(true);
  });

  it("supprime la photo : l'objet disparait et l'URL signee ne la sert plus", async () => {
    const stored = await service.store(await png(40, 20));
    const url = await service.signedUrl(stored.key);

    await service.remove(stored.key);

    await expect(readObject(stored.key)).rejects.toMatchObject({ name: 'NoSuchKey' });
    expect((await fetch(url!)).status).toBe(404);
  });

  it("refuse un fichier qui n'est pas une image (415) et n'ecrit rien dans le depot", async () => {
    const before = await countObjects();

    await expect(service.store(Buffer.from("ceci n'est pas une image"))).rejects.toBeInstanceOf(
      UnsupportedMediaTypeException,
    );

    expect(await countObjects()).toBe(before);
  });
});
