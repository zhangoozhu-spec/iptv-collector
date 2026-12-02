import { Channel, ChannelSource, ChannelUtil, Region } from '../model/Models';

export class ChannelMerger {
  static merge(channels: Channel[]): Channel[] {
    const map: Map<string, Channel> = new Map();
    for (let i = 0; i < channels.length; i++) {
      const channel: Channel = channels[i];
      const existing: Channel | undefined = map.get(channel.id);
      if (existing === undefined) {
        map.set(channel.id, ChannelUtil.clone(channel));
        continue;
      }
      for (let j = 0; j < channel.sources.length; j++) {
        const source: ChannelSource = channel.sources[j];
        const duplicated: boolean = existing.sources.some((item: ChannelSource) => item.url === source.url);
        if (!duplicated) {
          existing.sources.push(new ChannelSource(source.url, source.label));
        }
      }
      if (existing.logo.length === 0 && channel.logo.length > 0) {
        existing.logo = channel.logo;
      }
      if (existing.group.length === 0 && channel.group.length > 0) {
        existing.group = channel.group;
      }
    }

    const result: Channel[] = [];
    map.forEach((channel: Channel) => {
      result.push(channel);
    });
    result.sort((left: Channel, right: Channel) => {
      const leftOrder: number = ChannelMerger.regionOrder(left.region);
      const rightOrder: number = ChannelMerger.regionOrder(right.region);
      if (leftOrder !== rightOrder) {
        return leftOrder - rightOrder;
      }
      if (left.name < right.name) {
        return -1;
      }
      if (left.name > right.name) {
        return 1;
      }
      return 0;
    });
    return result;
  }

  private static regionOrder(region: Region): number {
    switch (region) {
      case Region.DOMESTIC:
        return 0;
      case Region.HKMO:
        return 1;
      case Region.OVERSEAS:
        return 2;
      default:
        return 3;
    }
  }
}