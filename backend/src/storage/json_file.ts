import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import { join } from 'node:path';

const SAVE_DELAY_MS = 1_000;

/**
 * Mirrors something kept in memory to one JSON file. This suits the single
 * server process the game runs as.
 */
export class JsonFile {
  private saveTimer: NodeJS.Timeout | null = null;
  private saving: Promise<void> = Promise.resolve();

  private constructor(
    private readonly path: string,
    private readonly label: string,
    private readonly snapshot: () => unknown,
  ) {}

  /**
   * Reads the file with `load`, and proves that the folder can be written to now
   * rather than after the first change. Returns null, and says so in the log, when it cannot.
   */
  static async open(options: {
    directory: string;
    name: string;
    /** What the file holds, for the log. */
    label: string;
    load: (stored: unknown) => void;
    snapshot: () => unknown;
  }): Promise<JsonFile | null> {
    const { directory, label, load, snapshot } = options;
    const path = join(directory, options.name);
    try {
      await mkdir(directory, { recursive: true });
      await read(path, label, load);
      await write(path, snapshot());
      console.log(`[storage] ${label} are saved in ${path}`);
      return new JsonFile(path, label, snapshot);
    } catch (error) {
      console.error(`[storage] Cannot save ${label} in ${directory}; they will be lost on restart.`, {
        reason: reasonFor(error),
      });
      return null;
    }
  }

  scheduleSave(): void {
    this.saveTimer ??= setTimeout(() => {
      this.saveTimer = null;
      this.save();
    }, SAVE_DELAY_MS);
  }

  /** Writes any unsaved change now. Call before the process stops. */
  async flush(): Promise<void> {
    if (this.saveTimer !== null) {
      clearTimeout(this.saveTimer);
      this.saveTimer = null;
      this.save();
    }
    await this.saving;
  }

  private save(): void {
    // One write at a time, so an older snapshot can never land on top of a newer one.
    this.saving = this.saving
      .then(() => write(this.path, this.snapshot()))
      .catch((error: unknown) => {
        console.error(`[storage] Could not save ${this.label}; will try again after the next change.`, {
          reason: reasonFor(error),
        });
      });
  }
}

async function read(path: string, label: string, load: (stored: unknown) => void): Promise<void> {
  let text: string;
  try {
    text = await readFile(path, 'utf8');
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return;
    throw error;
  }
  try {
    load(JSON.parse(text));
  } catch {
    // Never overwrite a damaged file: it may still be possible to repair by hand.
    const keptAs = `${path}.damaged-${Date.now()}`;
    await rename(path, keptAs);
    console.error(`[storage] The file with ${label} was unreadable. It was kept as ${keptAs}.`);
  }
}

/** Writes beside the real file first, so a crash mid-write cannot damage it. */
async function write(path: string, value: unknown): Promise<void> {
  await writeFile(`${path}.tmp`, JSON.stringify(value), 'utf8');
  await rename(`${path}.tmp`, path);
}

function reasonFor(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown error';
}
