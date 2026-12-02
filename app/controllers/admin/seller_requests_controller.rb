# Everyone who's asked for a console from another seller (SellerRequest): waiting first, oldest at the top, then
# decided. Approve or deny here (or from the orders queue, which comes back there); Clippy tells them either way
# (SellerRequestNotifier). For admins and shop staff.
class Admin::SellerRequestsController < Admin::BaseController
  for_shop_staff

  def index
    @pending = SellerRequest.pending.includes(project: :user).order(:created_at)
    @decided = SellerRequest.decided.includes(:decided_by, project: :user).order(decided_at: :desc)
  end

  def update
    ask = SellerRequest.find(params[:id])
    decided = ask.decide!(params[:decision].to_s, by: current_user)
    back = params[:from] == "orders" ? admin_orders_path : admin_seller_requests_path
    redirect_to back, alert: ("That one's been decided already." unless decided)
  end
end
