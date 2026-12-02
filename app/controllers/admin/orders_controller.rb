# Every console claimed with approved hours (Order): waiting to be ordered first, oldest at the top, then ordered.
# Order it from where it says, then mark it ordered here with the tracking link (or the order's link); Clippy tells
# them (OrderNotifier). One whose owner's asked for another seller waits on that, decided here or on the sellers page.
# For admins and shop staff.
class Admin::OrdersController < Admin::BaseController
  for_shop_staff

  def index
    @waiting = Order.waiting.includes(project: [ :user, :seller_requests ]).order(:created_at)
    @ordered = Order.ordered.includes(:ordered_by, project: :user).order(ordered_at: :desc)
  end

  def update
    order = Order.find(params[:id])
    problem = order.ordered!(by: current_user, tracking_url: params[:tracking_url])
    redirect_to admin_orders_path(anchor: (helpers.dom_id(order) if problem)), alert: problem
  end
end
