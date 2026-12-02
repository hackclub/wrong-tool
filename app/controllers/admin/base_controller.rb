# The admin pages. Anyone who isn't an admin gets a not found, so nobody learns they're there. The shop's pages
# (orders, sellers, and the admin home that leads to them) are for shop staff too (User#shop_staff?): they say so
# with `for_shop_staff`.
class Admin::BaseController < ApplicationController
  class_attribute :shop_staff_allowed, default: false
  before_action :require_admin

  def self.for_shop_staff
    self.shop_staff_allowed = true
  end

  private
    def require_admin
      allowed = shop_staff_allowed ? current_user&.shop_staff? : current_user&.admin?
      render file: Rails.public_path.join("404.html"), status: :not_found, layout: false unless allowed
    end
end
