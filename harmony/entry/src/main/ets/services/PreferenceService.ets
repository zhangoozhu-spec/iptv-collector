import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

const PREFERENCE_NAME: string = 'iptv_player_store';

export class PreferenceService {
  private static store: preferences.Preferences | null = null;

  static async init(context: common.UIAbilityContext): Promise<void> {
    if (this.store !== null) {
      return;
    }
    this.store = await preferences.getPreferences(context, PREFERENCE_NAME);
  }

  static async getString(key: string, defValue: string): Promise<string> {
    if (this.store === null) {
      return defValue;
    }
    const value: preferences.ValueType = await this.store.get(key, defValue);
    if (typeof value === 'string') {
      return value;
    }
    return defValue;
  }

  static async putString(key: string, value: string): Promise<void> {
    if (this.store === null) {
      return;
    }
    try {
      await this.store.put(key, value);
      await this.store.flush();
    } catch (err) {
      console.error(`persist preference failed: ${(err as Error).message}`);
    }
  }
}