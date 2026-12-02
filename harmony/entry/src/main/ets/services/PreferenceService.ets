import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

const PREFERENCE_NAME: string = 'iptv_player_store';

export class PreferenceService {
  private static store: preferences.Preferences | null = null;

  static async init(context: common.UIAbilityContext): Promise<void> {
    if (PreferenceService.store !== null) {
      return;
    }
    PreferenceService.store = await preferences.getPreferences(context, PREFERENCE_NAME);
  }

  static async getString(key: string, defValue: string): Promise<string> {
    if (PreferenceService.store === null) {
      return defValue;
    }
    const value: preferences.ValueType = await PreferenceService.store.get(key, defValue);
    if (typeof value === 'string') {
      return value;
    }
    return defValue;
  }

  static async putString(key: string, value: string): Promise<void> {
    if (PreferenceService.store === null) {
      return;
    }
    try {
      await PreferenceService.store.put(key, value);
      await PreferenceService.store.flush();
    } catch (err) {
      console.error(`persist preference failed: ${(err as Error).message}`);
    }
  }
}