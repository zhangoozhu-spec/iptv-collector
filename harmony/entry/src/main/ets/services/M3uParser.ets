import { Channel, ChannelSource, ChannelUtil, Region, RegionUtil, Subscription } from '../model/Models';

class ExtInfInfo {
  name: string = '';
  tvgId: string = '';
  tvgName: string = '';
  logo: string = '';
  group: string = '';
}

export class M3uParser {
  static parse(content: string, subscription: Subscription): Channel[] {
    const text: string = content.replace(/\r/g, '');
    const lines: string[] = text.split('\n');
    const channelMap: Map<string, Channel> = new Map();
    let info: ExtInfInfo = new ExtInfInfo();
    let hasInfo: boolean = false;

    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i].trim();
      if (line.length === 0) {
        continue;
      }
      if (line.startsWith('#EXTINF')) {
        info = M3uParser.parseExtInf(line);
        hasInfo = true;
        continue;
      }
      if (line.startsWith('#')) {
        continue;
      }
      if (!hasInfo) {
        continue;
      }
      const rawUrl: string = line.split('|')[0].trim();
      const url: string = M3uParser.resolveUrl(rawUrl, subscription.url);
      if (!M3uParser.isHttpUrl(url)) {
        hasInfo = false;
        continue;
      }

      let name: string = info.name;
      if (name.length === 0) {
        name = info.tvgName.length > 0 ? info.tvgName : '未命名频道';
      }
      const region: Region = RegionUtil.infer(name, info.group, subscription.region);
      const normalized: string = ChannelUtil.normalize(name);
      const id: string = ChannelUtil.makeId(region, normalized);
      const existing: Channel | undefined = channelMap.get(id);
      if (existing !== undefined) {
        const duplicated: boolean = existing.sources.some((source: ChannelSource) => source.url === url);
        if (!duplicated) {
          existing.sources.push(new ChannelSource(url, `${subscription.name} · 线路${existing.sources.length + 1}`));
        }
      } else {
        const channel: Channel = new Channel(id, name, region, info.group);
        channel.tvgId = info.tvgId;
        channel.tvgName = info.tvgName;
        channel.logo = info.logo;
        channel.sources.push(new ChannelSource(url, `${subscription.name} · 线路1`));
        channelMap.set(id, channel);
      }
      hasInfo = false;
    }

    const result: Channel[] = [];
    channelMap.forEach((channel: Channel) => {
      result.push(channel);
    });
    return result;
  }

  private static parseExtInf(line: string): ExtInfInfo {
    const info: ExtInfInfo = new ExtInfInfo();
    const attrRegex: RegExp = /([a-zA-Z0-9_-]+)="([^"]*)"/g;
    let match: RegExpExecArray | null = attrRegex.exec(line);
    while (match !== null) {
      const key: string = match[1].toLowerCase();
      const value: string = match[2];
      if (key === 'tvg-id') {
        info.tvgId = value;
      } else if (key === 'tvg-name') {
        info.tvgName = value;
      } else if (key === 'tvg-logo') {
        info.logo = value;
      } else if (key === 'group-title') {
        info.group = value;
      }
      match = attrRegex.exec(line);
    }
    const commaIndex: number = line.lastIndexOf(',');
    if (commaIndex >= 0) {
      info.name = line.substring(commaIndex + 1).trim();
    }
    return info;
  }

  private static resolveUrl(url: string, baseUrl: string): string {
    if (url.length === 0) {
      return url;
    }
    if (/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(url)) {
      return url;
    }
    if (url.startsWith('//')) {
      return `https:${url}`;
    }
    if (url.startsWith('/')) {
      const schemeIndex: number = baseUrl.indexOf('://');
      if (schemeIndex > 0) {
        const hostStart: number = schemeIndex + 3;
        const pathIndex: number = baseUrl.indexOf('/', hostStart);
        if (pathIndex > 0) {
          return `${baseUrl.substring(0, pathIndex)}${url}`;
        }
      }
      return url;
    }
    const lastSlash: number = baseUrl.lastIndexOf('/');
    if (lastSlash > 0) {
      return `${baseUrl.substring(0, lastSlash + 1)}${url}`;
    }
    return url;
  }

  private static isHttpUrl(url: string): boolean {
    return /^https?:\/\//i.test(url);
  }
}