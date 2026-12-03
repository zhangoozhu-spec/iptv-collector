export enum Region {
  DOMESTIC = 'domestic',
  HKMO = 'hkmo',
  OVERSEAS = 'overseas',
  AGGREGATE = 'aggregate'
}

export class RegionOption {
  key: string;
  label: string;

  constructor(key: string, label: string) {
    this.key = key;
    this.label = label;
  }
}

export const REGION_FILTERS: RegionOption[] = [
  new RegionOption('all', '全部'),
  new RegionOption(Region.DOMESTIC, '国内'),
  new RegionOption(Region.HKMO, '港澳台'),
  new RegionOption(Region.OVERSEAS, '国外')
];

export class CategoryOption {
  key: string;
  label: string;

  constructor(key: string = '', label: string = '') {
    this.key = key;
    this.label = label;
  }
}

export const CATEGORY_FILTERS: CategoryOption[] = [
  new CategoryOption('all', '全部'),
  new CategoryOption('cctv', '央视'),
  new CategoryOption('satellite', '卫视'),
  new CategoryOption('local', '地方台'),
  new CategoryOption('hkmo', '港澳台'),
  new CategoryOption('overseas', '国外'),
  new CategoryOption('other', '其他')
];

export const SUB_REGION_OPTIONS: RegionOption[] = [
  new RegionOption(Region.DOMESTIC, '国内'),
  new RegionOption(Region.HKMO, '港澳台'),
  new RegionOption(Region.OVERSEAS, '国外'),
  new RegionOption(Region.AGGREGATE, '聚合')
];

export class ChannelSource {
  url: string;
  label: string;

  constructor(url: string = '', label: string = '线路') {
    this.url = url;
    this.label = label;
  }
}

@Observed
export class Channel {
  id: string;
  name: string;
  tvgId: string;
  tvgName: string;
  logo: string;
  group: string;
  region: Region;
  sources: ChannelSource[];
  isFavorite: boolean;

  constructor(id: string = '', name: string = '', region: Region = Region.DOMESTIC, group: string = '') {
    this.id = id;
    this.name = name;
    this.region = region;
    this.group = group;
    this.tvgId = '';
    this.tvgName = '';
    this.logo = '';
    this.sources = [];
    this.isFavorite = false;
  }
}

@Observed
export class Subscription {
  id: string;
  name: string;
  url: string;
  region: Region;
  enabled: boolean;
  lastRefresh: number;
  channelCount: number;
  errorMessage: string;

  constructor(id: string = '', name: string = '', url: string = '', region: Region = Region.DOMESTIC,
    enabled: boolean = true) {
    this.id = id;
    this.name = name;
    this.url = url;
    this.region = region;
    this.enabled = enabled;
    this.lastRefresh = 0;
    this.channelCount = 0;
    this.errorMessage = '';
  }
}

export class ProxySettings {
  enabled: boolean;
  host: string;
  port: number;
  username: string;
  password: string;

  constructor(enabled: boolean = false, host: string = '', port: number = 0, username: string = '',
    password: string = '') {
    this.enabled = enabled;
    this.host = host;
    this.port = port;
    this.username = username;
    this.password = password;
  }

  clone(): ProxySettings {
    return new ProxySettings(this.enabled, this.host, this.port, this.username, this.password);
  }
}

export class PlayerParams {
  channel: Channel;
  sourceIndex: number;

  constructor(channel: Channel, sourceIndex: number = 0) {
    this.channel = channel;
    this.sourceIndex = sourceIndex;
  }
}

export class RegionUtil {
  static label(region: Region): string {
    switch (region) {
      case Region.DOMESTIC:
        return '国内';
      case Region.HKMO:
        return '港澳台';
      case Region.OVERSEAS:
        return '国外';
      case Region.AGGREGATE:
        return '聚合';
      default:
        return '其他';
    }
  }

  static color(region: Region): string {
    switch (region) {
      case Region.DOMESTIC:
        return '#5B7CFA';
      case Region.HKMO:
        return '#33D6C4';
      case Region.OVERSEAS:
        return '#9A7BFF';
      case Region.AGGREGATE:
        return '#FFB84D';
      default:
        return '#8D98B2';
    }
  }

  static fromKey(key: string): Region {
    switch (key) {
      case Region.HKMO:
        return Region.HKMO;
      case Region.OVERSEAS:
        return Region.OVERSEAS;
      case Region.AGGREGATE:
        return Region.AGGREGATE;
      default:
        return Region.DOMESTIC;
    }
  }

  static infer(name: string, group: string, subscriptionRegion: Region): Region {
    if (subscriptionRegion !== Region.AGGREGATE) {
      return subscriptionRegion;
    }
    const text: string = `${name} ${group}`.toLowerCase();
    const hkKeys: string[] = [
      '香港', '澳门', '台湾', '港澳', 'tvb', 'tvbs', '凤凰', '翡翠', '明珠', '亚视',
      'viutv', 'viu', 'hktv', 'nowtv', 'now新闻', '东森', '中天', '三立', '民视', '无线新闻'
    ];
    for (let i = 0; i < hkKeys.length; i++) {
      if (text.indexOf(hkKeys[i]) >= 0) {
        return Region.HKMO;
      }
    }
    const overseasKeys: string[] = [
      '美国', '英国', '日本', '韩国', '法国', '德国', '俄罗斯', '意大利', '西班牙', '加拿大',
      '澳大利亚', '新西兰', '印度', '新加坡', '马来西亚', '泰国', '越南', '菲律宾', '印尼',
      '国际', '海外', '国外', '欧洲', '美洲', '非洲', '亚洲', 'cnn', 'bbc', 'nhk', 'fox', 'discovery', 'national geographic',
      'sky news', 'al jazeera', 'france 24', 'abc news', 'nbc', 'cbs', 'espn', 'mtv'
    ];
    for (let i = 0; i < overseasKeys.length; i++) {
      if (text.indexOf(overseasKeys[i]) >= 0) {
        return Region.OVERSEAS;
      }
    }
    return Region.DOMESTIC;
  }
}

export class ChannelCategory {
  static key(channel: Channel): string {
    if (channel.region === Region.HKMO) {
      return 'hkmo';
    }
    if (channel.region === Region.OVERSEAS) {
      return 'overseas';
    }
    const text: string = `${channel.name} ${channel.group}`.toLowerCase();
    if (text.indexOf('cctv') >= 0 || text.indexOf('cgtn') >= 0 || text.indexOf('央视') >= 0 ||
      text.indexOf('中央') >= 0 || text.indexOf('cetv') >= 0) {
      return 'cctv';
    }
    if (text.indexOf('卫视') >= 0) {
      return 'satellite';
    }
    if (channel.region === Region.DOMESTIC) {
      return 'local';
    }
    return 'other';
  }

  static label(key: string): string {
    switch (key) {
      case 'cctv':
        return '央视';
      case 'satellite':
        return '卫视';
      case 'local':
        return '地方台';
      case 'hkmo':
        return '港澳台';
      case 'overseas':
        return '国外';
      default:
        return '其他';
    }
  }
}

export class ChannelUtil {
  static normalize(name: string): string {
    return name.toLowerCase()
      .replace(/\s+/g, '')
      .replace(/[·\-—_]/g, '')
      .replace(/[（）()【】\[\]]/g, '');
  }

  static makeId(region: Region, normalizedName: string): string {
    let hash: number = 0;
    for (let i = 0; i < normalizedName.length; i++) {
      hash = ((hash << 5) - hash + normalizedName.charCodeAt(i)) | 0;
    }
    const abs: number = hash < 0 ? -hash : hash;
    return `${region}-${abs.toString(36)}`;
  }

  static initial(name: string): string {
    if (name.length === 0) {
      return 'TV';
    }
    if (name.length <= 2) {
      return name;
    }
    return name.substring(0, 2);
  }

  static clone(channel: Channel): Channel {
    const copy: Channel = new Channel(channel.id, channel.name, channel.region, channel.group);
    copy.tvgId = channel.tvgId;
    copy.tvgName = channel.tvgName;
    copy.logo = channel.logo;
    copy.isFavorite = channel.isFavorite;
    const sources: ChannelSource[] = [];
    if (channel.sources !== undefined) {
      channel.sources.forEach((source: ChannelSource) => {
        sources.push(new ChannelSource(source.url, source.label));
      });
    }
    copy.sources = sources;
    return copy;
  }

  static sourceCountLabel(channel: Channel): string {
    return `${channel.sources.length} 线路`;
  }
}

export class FormatUtil {
  static time(timestamp: number): string {
    if (timestamp <= 0) {
      return '从未刷新';
    }
    const date: Date = new Date(timestamp);
    const pad = (value: number): string => value < 10 ? `0${value}` : `${value}`;
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ` +
      `${pad(date.getHours())}:${pad(date.getMinutes())}`;
  }
}

export function createDefaultSubscriptions(): Subscription[] {
  const domestic: Subscription = new Subscription(
    'sub-domestic', '国内高清源',
    'https://raw.githubusercontent.com/zhangoozhu-spec/iptv-collector/main/data/full/domestic.m3u',
    Region.DOMESTIC, true);
  const overseas: Subscription = new Subscription(
    'sub-overseas', '国外频道源',
    'https://raw.githubusercontent.com/zhangoozhu-spec/iptv-collector/main/data/full/overseas.m3u',
    Region.OVERSEAS, true);
  const hkmo: Subscription = new Subscription(
    'sub-hkmo', '港澳台精选',
    'https://raw.githubusercontent.com/zhangoozhu-spec/iptv-collector/main/data/hkmo.m3u',
    Region.HKMO, true);
  const list: Subscription[] = [];
  list.push(domestic);
  list.push(overseas);
  list.push(hkmo);
  return list;
}