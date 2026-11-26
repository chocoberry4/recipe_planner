module Api
  module V1
    class SourdoughIngredientsController < SourdoughBaseController
      before_action { @record = find_session(params[:sourdough_session_id]) }

      def create
        ingredient = @record.ingredients.build(ingredient_params)
        ingredient.save ? render_session(@record, status: :created) : render_errors(ingredient)
      end

      def update
        ingredient = @record.ingredients.find(params[:id])
        ingredient.update(ingredient_params) ? render_session(@record) : render_errors(ingredient)
      end

      def destroy
        @record.ingredients.find(params[:id]).destroy
        render_session(@record)
      end

      private

      def ingredient_params
        params.require(:sourdough_ingredient).permit(:name, :quantity, :unit)
      end
    end
  end
end
