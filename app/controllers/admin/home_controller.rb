# The admin home (/admin): what's waiting on an admin, and every admin page with what it's for (Admin::NavHelper).
# Shop staff see it too, with only the pages they can open.
class Admin::HomeController < Admin::BaseController
  for_shop_staff

  def show
    @waiting = { "Orders" => Order.waiting.count, "Review" => Ship.in_review.where(review_approved_at: nil).count,
                 "Fraud check" => Ship.in_review.where(fraud_status: "unchecked").count,
                 "Extensions" => Extension.pending.count, "Sellers" => SellerRequest.pending.count }
    @totals = { "Projects" => Project.count, "People" => User.count }
  end
end
