import { common } from '@kit.AbilityKit';
import {
  Channel,
  ChannelSource,
  ChannelUtil,
  createDefaultSubscriptions,
  ProxySettings,
  Subscription,
  VodSource
} from './Models';
import { PreferenceService } from '../services/PreferenceService';
import { HttpService } from '../services/HttpService';
import { M3uParser } from '../services/M3uParser';
import { ChannelMerger } from '../services/ChannelMerger';

const KEY_SUBSCRIPTIONS: string = 'subscriptions';
const KEY_PROXY: string = 'proxy';
const KEY_FAVORITES: string = 'favorites';
const KEY_RECENT: string = 'recent';
const KEY_VOD: string = 'vod_sources';
const TEST_PROXY_URL: string =
  'https://raw.githubusercontent.com/zhangoozhu-spec/iptv-collector/main/data/full/domestic.m3u';

export class AppStore {
  private static instance: AppStore = new AppStore();

  static getInstance(): AppStore {
    return AppStore.instance;
  }

  initialized: boolean = false;
  subscriptions: Subscription[] = [];
  channels: Channel[] = [];
  favorites: Channel[] = [];
  recent: Channel[] = [];
  vodSources: VodSource[] = [];
  proxy: ProxySettings = new ProxySettings();
  refreshing: boolean = false;
  refreshMessage: string = '准备就绪';
  lastError: string = '';
  lastRefreshTime: number = 0;

  private channelVersion: number = 0;
  private subscriptionVersion: number = 0;
  private favoriteVersion: number = 0;
  private recentVersion: number = 0;
  private vodVersion: number = 0;

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.subscriptions = createDefaultSubscriptions();
    try {
      await PreferenceService.init(context);
      const subsText: string = await PreferenceService.getString(KEY_SUBSCRIPTIONS, '');
      this.subscriptions = this.parseSubscriptions(subsText);
      const proxyText: string = await PreferenceService.getString(KEY_PROXY, '');
      this.proxy = this.parseProxy(proxyText);
      const favoritesText: string = await PreferenceService.getString(KEY_FAVORITES, '');
      this.favorites = this.parseFavorites(favoritesText);
      const recentText: string = await PreferenceService.getString(KEY_RECENT, '');
      this.recent = this.parseChannels(recentText);
      const vodText: string = await PreferenceService.getString(KEY_VOD, '');
      this.vodSources = this.parseVodSources(vodText);
      if (subsText.length === 0) {
        await this.persistSubscriptions();
      }
    } catch (err) {
      console.error(`AppStore init failed: ${HttpService.errorText(err as Object)}`);
    }
    this.initialized = true;
    this.syncAllFlags();
  }

  async refreshAll(): Promise<void> {
    if (this.refreshing) {
      return;
    }
    const enabled: Subscription[] = this.subscriptions.filter((item: Subscription) => item.enabled);
    this.refreshing = true;
    this.lastError = '';
    this.refreshMessage = '正在连接订阅源...';
    this.syncRefreshFlags();

    if (enabled.length === 0) {
      this.channels = [];
      this.reconcileFavorites();
      this.refreshMessage = '没有启用中的订阅';
      this.refreshing = false;
      this.syncRefreshFlags();
      this.bumpChannels();
      return;
    }

    const aggregated: Channel[] = [];
    const errors: string[] = [];
    let successCount: number = 0;

    for (let i = 0; i < enabled.length; i++) {
      const sub: Subscription = enabled[i];
      this.refreshMessage = `正在刷新 ${i + 1}/${enabled.length}：${sub.name}`;
      this.syncRefreshFlags();
      try {
        const text: string = await HttpService.fetchText(sub.url, this.proxy);
        const parsed: Channel[] = M3uParser.parse(text, sub);
        sub.channelCount = parsed.length;
        sub.lastRefresh = Date.now();
        sub.errorMessage = '';
        parsed.forEach((channel: Channel) => {
          aggregated.push(channel);
        });
        successCount++;
      } catch (err) {
        const message: string = HttpService.errorText(err as Object);
        sub.errorMessage = message;
        errors.push(`${sub.name}: ${message}`);
      }
    }

    if (successCount > 0 || this.channels.length === 0) {
      this.channels = ChannelMerger.merge(aggregated);
    }
    this.reconcileFavorites();
    this.channels.forEach((channel: Channel) => {
      channel.isFavorite = this.isFavoriteId(channel.id);
    });
    this.lastError = errors.length > 0 ? errors.join('；') : '';
    this.lastRefreshTime = Date.now();
    this.refreshing = false;
    this.refreshMessage = successCount === enabled.length
      ? `刷新完成，共 ${this.channels.length} 个频道`
      : `完成 ${successCount}/${enabled.length}，${errors.length > 0 ? errors[0] : '部分源异常'}`;
    this.bumpChannels();
    this.bumpSubscriptions();
    this.syncRefreshFlags();
    await this.persistSubscriptions();
    await this.persistFavorites();
  }

  async refreshSubscription(sub: Subscription): Promise<void> {
    if (this.refreshing) {
      return;
    }
    this.refreshing = true;
    this.lastError = '';
    this.refreshMessage = `正在刷新：${sub.name}`;
    this.syncRefreshFlags();
    try {
      const text: string = await HttpService.fetchText(sub.url, this.proxy);
      const parsed: Channel[] = M3uParser.parse(text, sub);
      sub.channelCount = parsed.length;
      sub.lastRefresh = Date.now();
      sub.errorMessage = '';
      const combined: Channel[] = this.channels.concat(parsed);
      this.channels = ChannelMerger.merge(combined);
      this.reconcileFavorites();
      this.channels.forEach((channel: Channel) => {
        channel.isFavorite = this.isFavoriteId(channel.id);
      });
      this.refreshMessage = `刷新完成：${sub.name}，${parsed.length} 个频道`;
      this.lastRefreshTime = Date.now();
      this.bumpChannels();
      this.bumpSubscriptions();
      await this.persistSubscriptions();
      await this.persistFavorites();
    } catch (err) {
      const message: string = HttpService.errorText(err as Object);
      sub.errorMessage = message;
      this.lastError = `${sub.name}: ${message}`;
      this.refreshMessage = `刷新失败：${sub.name}`;
      this.bumpSubscriptions();
      await this.persistSubscriptions();
    } finally {
      this.refreshing = false;
      this.syncRefreshFlags();
    }
  }

  addSubscription(sub: Subscription): void {
    const list: Subscription[] = this.subscriptions.slice();
    list.push(sub);
    this.subscriptions = list;
    this.bumpSubscriptions();
    this.persistSubscriptions().catch((err: Error) => {
      console.error(`persist subscriptions failed: ${err.message}`);
    });
  }

  removeSubscription(id: string): void {
    const list: Subscription[] = this.subscriptions.filter((item: Subscription) => item.id !== id);
    this.subscriptions = list;
    this.bumpSubscriptions();
    this.persistSubscriptions().catch((err: Error) => {
      console.error(`persist subscriptions failed: ${err.message}`);
    });
    this.refreshAll().catch((err: Error) => {
      console.error(`refresh after remove failed: ${err.message}`);
    });
  }

  setSubscriptionEnabled(sub: Subscription, enabled: boolean): void {
    sub.enabled = enabled;
    this.bumpSubscriptions();
    this.persistSubscriptions().catch((err: Error) => {
      console.error(`persist subscriptions failed: ${err.message}`);
    });
    this.refreshAll().catch((err: Error) => {
      console.error(`refresh after toggle failed: ${err.message}`);
    });
  }

  toggleFavorite(channel: Channel): void {
    const index: number = this.favorites.findIndex((item: Channel) => item.id === channel.id);
    const list: Channel[] = this.favorites.slice();
    if (index >= 0) {
      list.splice(index, 1);
      channel.isFavorite = false;
    } else {
      const copy: Channel = ChannelUtil.clone(channel);
      copy.isFavorite = true;
      list.unshift(copy);
      channel.isFavorite = true;
    }
    this.favorites = list;
    this.updateChannelFavorite(channel.id, channel.isFavorite);
    this.bumpFavorites();
    this.persistFavorites().catch((err: Error) => {
      console.error(`persist favorites failed: ${err.message}`);
    });
  }

  addRecent(channel: Channel): void {
    const list: Channel[] = this.recent.filter((item: Channel) => item.id !== channel.id);
    const copy: Channel = ChannelUtil.clone(channel);
    copy.isFavorite = this.isFavoriteId(channel.id);
    list.unshift(copy);
    this.recent = list.slice(0, 12);
    this.bumpRecent();
    this.persistRecent().catch((err: Error) => {
      console.error(`persist recent failed: ${err.message}`);
    });
  }

  clearFavorites(): void {
    this.favorites = [];
    this.channels.forEach((channel: Channel) => {
      channel.isFavorite = false;
    });
    this.bumpFavorites();
    this.persistFavorites().catch((err: Error) => {
      console.error(`persist favorites failed: ${err.message}`);
    });
  }

  clearRecent(): void {
    this.recent = [];
    this.bumpRecent();
    this.persistRecent().catch((err: Error) => {
      console.error(`persist recent failed: ${err.message}`);
    });
  }

  addVodSource(name: string, url: string, type: string): void {
    const id: string = `vod_${Date.now()}_${Math.floor(Math.random() * 10000)}`;
    this.vodSources.unshift(new VodSource(id, name, url, type, true));
    this.bumpVod();
    this.persistVodSources().catch((err: Error) => {
      console.error(`persist vod failed: ${err.message}`);
    });
  }

  removeVodSource(id: string): void {
    this.vodSources = this.vodSources.filter((item: VodSource) => item.id !== id);
    this.bumpVod();
    this.persistVodSources().catch((err: Error) => {
      console.error(`persist vod failed: ${err.message}`);
    });
  }

  toggleVodSource(id: string): void {
    this.vodSources.forEach((item: VodSource) => {
      if (item.id === id) {
        item.enabled = !item.enabled;
      }
    });
    this.bumpVod();
    this.persistVodSources().catch((err: Error) => {
      console.error(`persist vod failed: ${err.message}`);
    });
  }

  saveProxy(proxy: ProxySettings): void {
    this.proxy = proxy.clone();
    PreferenceService.putString(KEY_PROXY, JSON.stringify(this.proxy)).catch((err: Error) => {
      console.error(`persist proxy failed: ${err.message}`);
    });
  }

  async probeProxy(proxy: ProxySettings): Promise<number> {
    return await HttpService.probe(TEST_PROXY_URL, proxy);
  }

  private isFavoriteId(id: string): boolean {
    return this.favorites.some((item: Channel) => item.id === id);
  }

  private updateChannelFavorite(id: string, value: boolean): void {
    this.channels.forEach((channel: Channel) => {
      if (channel.id === id) {
        channel.isFavorite = value;
      }
    });
  }

  private reconcileFavorites(): void {
    const updated: Channel[] = [];
    this.favorites.forEach((favorite: Channel) => {
      let current: Channel | undefined = undefined;
      for (let i = 0; i < this.channels.length; i++) {
        if (this.channels[i].id === favorite.id) {
          current = this.channels[i];
          break;
        }
      }
      if (current !== undefined) {
        current.isFavorite = true;
        updated.push(current);
      } else {
        const copy: Channel = ChannelUtil.clone(favorite);
        copy.isFavorite = true;
        updated.push(copy);
      }
    });
    this.favorites = updated;
    this.bumpFavorites();
  }

  private syncAllFlags(): void {
    this.syncRefreshFlags();
    AppStorage.setOrCreate('channelsVersion', this.channelVersion);
    AppStorage.setOrCreate('subscriptionsVersion', this.subscriptionVersion);
    AppStorage.setOrCreate('favoritesVersion', this.favoriteVersion);
    AppStorage.setOrCreate('recentVersion', this.recentVersion);
    AppStorage.setOrCreate('vodVersion', this.vodVersion);
  }

  private syncRefreshFlags(): void {
    AppStorage.setOrCreate('refreshing', this.refreshing);
    AppStorage.setOrCreate('refreshMessage', this.refreshMessage);
    AppStorage.setOrCreate('lastError', this.lastError);
    AppStorage.setOrCreate('lastRefreshTime', this.lastRefreshTime);
  }

  private bumpChannels(): void {
    this.channelVersion++;
    AppStorage.setOrCreate('channelsVersion', this.channelVersion);
  }

  private bumpSubscriptions(): void {
    this.subscriptionVersion++;
    AppStorage.setOrCreate('subscriptionsVersion', this.subscriptionVersion);
  }

  private bumpFavorites(): void {
    this.favoriteVersion++;
    AppStorage.setOrCreate('favoritesVersion', this.favoriteVersion);
  }

  private bumpRecent(): void {
    this.recentVersion++;
    AppStorage.setOrCreate('recentVersion', this.recentVersion);
  }

  private bumpVod(): void {
    this.vodVersion++;
    AppStorage.setOrCreate('vodVersion', this.vodVersion);
  }

  private parseVodSources(text: string): VodSource[] {
    if (text.length === 0) {
      return [];
    }
    try {
      const raw: VodSource[] = JSON.parse(text) as VodSource[];
      const list: VodSource[] = [];
      raw.forEach((item: VodSource) => {
        list.push(new VodSource(item.id, item.name, item.url, item.type,
          item.enabled !== undefined ? item.enabled : true));
      });
      return list;
    } catch (err) {
      return [];
    }
  }

  private parseSubscriptions(text: string): Subscription[] {
    if (text.length === 0) {
      return createDefaultSubscriptions();
    }
    try {
      const raw: Subscription[] = JSON.parse(text) as Subscription[];
      if (raw.length === 0) {
        return createDefaultSubscriptions();
      }
      const list: Subscription[] = [];
      raw.forEach((item: Subscription) => {
        const sub: Subscription = new Subscription(item.id, item.name, item.url, item.region, item.enabled);
        sub.lastRefresh = item.lastRefresh !== undefined ? item.lastRefresh : 0;
        sub.channelCount = item.channelCount !== undefined ? item.channelCount : 0;
        sub.errorMessage = item.errorMessage !== undefined ? item.errorMessage : '';
        list.push(sub);
      });
      return list;
    } catch (err) {
      return createDefaultSubscriptions();
    }
  }

  private parseProxy(text: string): ProxySettings {
    if (text.length === 0) {
      return new ProxySettings();
    }
    try {
      const raw: ProxySettings = JSON.parse(text) as ProxySettings;
      return new ProxySettings(raw.enabled, raw.host, raw.port, raw.username, raw.password);
    } catch (err) {
      return new ProxySettings();
    }
  }

  private parseFavorites(text: string): Channel[] {
    const channels: Channel[] = this.parseChannels(text);
    channels.forEach((channel: Channel) => {
      channel.isFavorite = true;
    });
    return channels;
  }

  private parseChannels(text: string): Channel[] {
    if (text.length === 0) {
      return [];
    }
    try {
      const raw: Channel[] = JSON.parse(text) as Channel[];
      const list: Channel[] = [];
      raw.forEach((item: Channel) => {
        const channel: Channel = new Channel(item.id, item.name, item.region, item.group);
        channel.tvgId = item.tvgId !== undefined ? item.tvgId : '';
        channel.tvgName = item.tvgName !== undefined ? item.tvgName : '';
        channel.logo = item.logo !== undefined ? item.logo : '';
        channel.isFavorite = item.isFavorite !== undefined ? item.isFavorite : false;
        const sources: ChannelSource[] = [];
        if (item.sources !== undefined) {
          item.sources.forEach((source: ChannelSource) => {
            sources.push(new ChannelSource(source.url, source.label));
          });
        }
        channel.sources = sources;
        list.push(channel);
      });
      return list;
    } catch (err) {
      return [];
    }
  }

  private async persistSubscriptions(): Promise<void> {
    await PreferenceService.putString(KEY_SUBSCRIPTIONS, JSON.stringify(this.subscriptions));
  }

  private async persistFavorites(): Promise<void> {
    await PreferenceService.putString(KEY_FAVORITES, JSON.stringify(this.favorites));
  }

  private async persistRecent(): Promise<void> {
    await PreferenceService.putString(KEY_RECENT, JSON.stringify(this.recent));
  }

  private async persistVodSources(): Promise<void> {
    await PreferenceService.putString(KEY_VOD, JSON.stringify(this.vodSources));
  }
}