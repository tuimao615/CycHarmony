/**
 * 次元城动画 鸿蒙版 —— 数据模型
 * 字段名与后端 JSON（snake_case）保持一致，避免额外映射。
 */

export interface ApiResp<T> {
  code: number;
  msg: string;
  data: T;
}

export interface Pager {
  page: number;
  page_size: number;
  total: number;
}

export interface ListResp<T> {
  list: T[];
  pager?: Pager;
}

/** 列表卡片 / 搜索结果 */
export interface VideoCard {
  video_id: number;
  zone_id: number;
  title: string;
  description?: string;
  cover_url: string;
  remarks?: string;
  area?: string;
  year?: number;
  version?: string;
  score?: number;
  hits?: number;
  total?: number;
  tags?: string[];
  categories?: string[];
}

export interface PlayFrom {
  code: string;
  title: string;
  count: number;
}

/** 续播进度（progress / duration 单位：毫秒） */
export interface WatchProgress {
  section_id: number;
  section_title?: string;
  progress: number;
  duration: number;
  update_time?: string;
}

/** 番剧详情 */
export interface VideoDetail {
  id: number;
  zone_id?: number;
  title: string;
  description?: string;
  cover_url: string;
  publish_date?: string;
  subtitle?: string;
  english_title?: string;
  state?: string;
  director?: string[];
  actor?: string[];
  writer?: string;
  remarks?: string;
  weekday?: number;
  area?: string;
  language?: string;
  year?: number;
  version?: string;
  score?: number;
  score_all?: number;
  score_num?: number;
  bangumi_id?: number;
  hits?: number;
  hits_day?: number;
  hits_week?: number;
  hits_month?: number;
  total?: number;
  completed?: boolean;
  tags?: string[];
  categories?: string[];
  play_from?: PlayFrom[];
  watch_progress?: WatchProgress;
  favorite_category?: string;
}

export interface Section {
  id: number;
  title: string;
}

export interface PlayUrl {
  name: string;
  url: string;
}

export interface DanmakuItem {
  id: number;
  user_id: number;
  content: string;
  time_point: number;
  color: number;
  mode?: string;
}

export interface UserInfo {
  id: number;
  username?: string;
  nickname: string;
  email?: string;
  avatar_url?: string;
  group_name?: string;
  end_time?: string;
}

export interface LoginResp {
  token: string;
  expires_at?: string;
  user: UserInfo;
}

/** 观看历史（progress / duration 单位：毫秒） */
export interface HistoryItem {
  id: number;
  video_id: number;
  section_id: number;
  section_title?: string;
  progress: number;
  duration: number;
  update_time?: string;
  video?: VideoCard;
}

export interface FavoriteItem {
  id: number;
  video_id: number;
  category: string;
  video?: VideoCard;
}

export interface ZoneFilters {
  tags?: string[];
  categories?: string[];
  areas?: string[];
  languages?: string[];
  years?: string[];
}

export interface Zone {
  id: number;
  name: string;
  filters?: ZoneFilters;
}

export interface HomeGroup {
  id: number;
  name: string;
  link_type: string;
  zone_id?: number;
  topic_id?: number;
  videos: VideoCard[];
}

export interface WeekdayGroup {
  weekday: number;
  videos: VideoCard[];
}

export interface RankGroup {
  id: number;
  name: string;
  type: string;
  video_count: number;
}

export interface Topic {
  id: number;
  name: string;
  cover_url?: string;
  description?: string;
}

export interface Notice {
  id: number;
  title: string;
  content: string;
}

export interface Advert {
  id: number;
  name: string;
  position: string;
  content: string;
  action_type: string;
  action_value: string;
}

export interface CommentItem {
  id: number;
  user_id: number;
  user_nickname?: string;
  user_avatar_url?: string;
  content: string;
  like_count?: number;
  create_time?: string;
  is_liked?: boolean;
  reply_count?: number;
  replies?: CommentItem[];
  video_id?: number;
  parent_id?: number | null;
  pinned?: boolean;
}

/** 发表评论 / 回复：POST /comments（与网页端 body 一致，parent_id 为空表示主楼） */
export interface CommentPostBody {
  video_id: number;
  content: string;
  parent_id: number | null;
}

/** 弹幕列表（后端字段是 items，不是 list） */
export interface DanmakuResp {
  items: DanmakuItem[];
  count?: number;
}

/** 搜索热词 / 联想 */
export interface HotResp {
  keywords: string[];
}

export interface SuggestResp {
  suggestions: string[];
}

/** 分页请求通用参数 */
export interface PageQuery {
  page: number;
  page_size: number;
}

/** 请求体 */
export interface LoginBody {
  username: string;
  password: string;
}

export interface RegisterBody {
  username: string;
  password: string;
  email: string;
  email_code: string;
}

export interface ReportBody {
  video_id: number;
  player_code: string;
  episode_index: number;
  progress: number;
  duration: number;
}

export interface FavoriteBody {
  video_id: number;
  category: string;
}

export interface DanmakuBody {
  section_id: number;
  content: string;
  time_point: number;
  color: number;
  mode: string;
}
