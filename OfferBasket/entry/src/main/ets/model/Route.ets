/**
 * 页面路由参数（统一用一个类，避免 pushPathByName 传原始类型）。
 * id    ：投递记录 id（detail / mock / 编辑录入时使用）
 * mode  ：add 页的打开方式，'manual' = 直接展开手动表单
 */
export class RouteParam {
  id: string;
  mode: string;

  constructor(id: string = '', mode: string = '') {
    this.id = id;
    this.mode = mode;
  }
}
